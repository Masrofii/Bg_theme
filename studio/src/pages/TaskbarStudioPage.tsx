import { useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Divider } from "../components/ui/Surface";
import { Button } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { ColorField, Segmented, Select, Slider, ToggleRow } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { DesktopPreview, type TaskbarAlign, type TaskbarStyle } from "../components/desktop/DesktopPreview";
import { isHex, cx } from "../lib/utils";
import type { ShellPreset, TaskbarContextState, TaskbarState } from "../lib/types";

const styles: { value: TaskbarStyle; label: string; copy: string; swatch: string }[] = [
  { value: "acrylic", label: "Acrylic", copy: "Frosted desktop material", swatch: "bg-white/[0.16] backdrop-blur-md" },
  { value: "blur", label: "Blur", copy: "Translucent Gaussian blur", swatch: "bg-white/[0.07] backdrop-blur-sm" },
  { value: "clear", label: "Clear", copy: "Fully transparent shell", swatch: "border-dashed bg-transparent" },
  { value: "opaque", label: "Opaque", copy: "Solid obsidian surface", swatch: "bg-[#12191B]" },
];

const contextOrder = ["desktop", "visibleWindow", "maximizedWindow", "start", "search", "taskView", "batterySaver"];

interface TaskbarApplyResult {
  style: string;
  color: string;
  alpha: number;
  contexts: Record<string, TaskbarContextState>;
  applied: boolean;
  verified: boolean;
  state: string;
  readback: Record<string, TaskbarContextState>;
  alignment?: { requested: string; applied: boolean; supported: boolean; pending: boolean; detail: string; settingsUri: string };
  dock?: { applied: boolean; error?: string };
  restart?: { requested: boolean; running: boolean };
  pixelCheck?: { available: boolean; changed: boolean; before?: { color?: string; luminance?: number }; after?: { color?: string; luminance?: number } };
}

function fallbackContexts(taskbar: TaskbarState): Record<string, TaskbarContextState> {
  const source = taskbar.contexts ?? {};
  const result: Record<string, TaskbarContextState> = {};
  for (const key of contextOrder) {
    const current = source[key] as TaskbarContextState | undefined;
    result[key] =
      current ?? {
        label: key === "desktop" ? "Desktop" : key,
        changes: key !== "desktop",
        accent: taskbar.accent ?? "blur",
        color: isHex(taskbar.color ?? "") ? taskbar.color! : "#101418",
        alpha: taskbar.alpha ?? 255,
        rawColor: "#00000000",
        enabled: key !== "desktop",
        showPeek: false,
        showLine: false,
        blurRadius: 9,
      };
  }
  return result;
}

export function TaskbarStudioPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const { taskbar, themes, settings, wallpapers, start, shell } = data;
  const activeWallpaper = wallpapers.find((item) => item.applied) ?? wallpapers[0] ?? null;
  const themeAccent = themes.find((theme) => theme.name === settings.theme)?.accent ?? "#22D3EE";
  const initialStyle = (["blur", "acrylic", "clear", "opaque"] as const).includes(taskbar.accent as TaskbarStyle)
    ? (taskbar.accent as TaskbarStyle)
    : "acrylic";
  const [style, setStyle] = useState<TaskbarStyle>(initialStyle);
  const [alignment, setAlignment] = useState<TaskbarAlign>(taskbar.alignment === "left" ? "left" : "center");
  const [color, setColor] = useState(isHex(taskbar.color ?? "") ? taskbar.color! : themeAccent);
  const [alpha, setAlpha] = useState(taskbar.alpha ?? 255);
  const [contexts, setContexts] = useState<Record<string, TaskbarContextState>>(() => fallbackContexts(taskbar));
  const [dock, setDock] = useState({ position: "bottom", iconSize: 46, opacity: 0.78, magnify: true, enabled: shell.modules?.dock?.enabled ?? false });
  const [applying, setApplying] = useState(false);
  const [restoring, setRestoring] = useState("");
  const [presetApplying, setPresetApplying] = useState("");
  const [moduleBusy, setModuleBusy] = useState("");
  const [hostBusy, setHostBusy] = useState("");
  const [result, setResult] = useState<TaskbarApplyResult | null>(null);
  const [preview, setPreview] = useState({ search: true, widgets: true, taskbar: true });
  const [windowsAccentLoading, setWindowsAccentLoading] = useState(false);

  const canEdit = taskbar.installed && taskbar.editable;
  const nativeAlignment = taskbar.capabilities?.nativeAlignment ?? taskbar.alignmentInfo?.supported ?? false;

  const updateContext = (key: string, patch: Partial<TaskbarContextState>) => {
    setContexts((current) => ({ ...current, [key]: { ...current[key], ...patch } }));
  };

  const apply = async () => {
    setApplying(true);
    const payloadContexts: Record<string, unknown> = {};
    for (const key of contextOrder) {
      if (key === "desktop") continue;
      const entry = contexts[key];
      payloadContexts[key] = {
        accent: entry.accent,
        color: entry.color,
        alpha: entry.alpha,
        enabled: entry.enabled,
        showPeek: entry.showPeek,
        showLine: entry.showLine,
        blurRadius: entry.blurRadius,
      };
    }
    const response = await execute<TaskbarApplyResult>(
      "taskbar_set",
      {
        style,
        color,
        alpha,
        alignment,
        contexts: payloadContexts,
        dock: { ...dock, enabled: dock.enabled },
      },
      { refresh: false },
    );
    if (response) {
      setResult(response);
      if (response.verified) toast("Taskbar verified", "success", "TranslucentTB readback matches the requested appearance.");
      else if (response.applied) toast("Taskbar saved with notes", "info", "Review the readback and warnings before relying on this style.");
    }
    await useStudio.getState().refresh();
    setApplying(false);
  };

  const restore = async (mode: "previous" | "windows") => {
    setRestoring(mode);
    const response = await execute<{ restored: boolean; mode: string }>(
      "taskbar_restore",
      { mode },
      { success: mode === "previous" ? "Previous taskbar appearance restored" : "Windows default taskbar restored" },
    );
    if (response) setResult(null);
    setRestoring("");
  };

  const applyPreset = async (preset: ShellPreset) => {
    setPresetApplying(preset.id);
    await execute(
      "shell_preset",
      { id: preset.id },
      { success: `${preset.name} applied to the live shell`, refresh: true },
    );
    setPresetApplying("");
  };

  const toggleModule = async (key: "nowPlaying" | "spectrum" | "dock" | "topBar" | "launchpad", label: string, value: boolean) => {
    setModuleBusy(key);
    await execute(
      "shell_set_widgets",
      { [key]: value },
      { success: `${label} ${value ? "enabled" : "disabled"} in ShellHost`, refresh: true },
    );
    setModuleBusy("");
  };

  const toggleHostAutostart = async (value: boolean) => {
    setHostBusy("autostart");
    await execute(
      "shell_autostart",
      { enabled: value },
      { success: value ? "ShellHost will start with Windows" : "ShellHost startup shortcut removed", refresh: true },
    );
    setHostBusy("");
  };

  const hostAction = async (action: "shell_restart" | "shell_stop") => {
    setHostBusy(action);
    await execute(
      action,
      {},
      {
        success: action === "shell_restart" ? "ShellHost restarted" : "ShellHost stopped",
        refresh: true,
      },
    );
    setHostBusy("");
  };

  const applyWindowsAccent = async () => {
    setWindowsAccentLoading(true);
    await execute("start_accent_apply", { name: settings.theme }, { success: "Windows accent synchronized" });
    setWindowsAccentLoading(false);
  };

  const launch = () => {
    if (!taskbar.launchTarget) {
      toast("TranslucentTB launch target was not found", "error");
      return;
    }
    execute("open_target", { target: taskbar.launchTarget }, { success: "Launching TranslucentTB" });
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={taskbar.installed ? (taskbar.running ? "success" : "warning") : "danger"} pulse={taskbar.running} />
            {taskbar.installed ? `TranslucentTB ${taskbar.version ?? ""}` : "TranslucentTB not detected"}
          </>
        }
        title="Taskbar Studio"
        description="Every surface, context and alpha value is written to TranslucentTB and read back. Native alignment is capability-gated; the custom dock works on Windows 10 and 11."
        actions={
          <>
            <Button icon="settings" onClick={() => execute("open_uri", { uri: taskbar.capabilities?.settingsUri ?? "ms-settings:taskbar" }, { success: "Opened Windows taskbar settings", refresh: false })}>
              Windows settings
            </Button>
            <Button variant="primary" icon="check" disabled={!canEdit} loading={applying} onClick={apply}>
              Apply taskbar style
            </Button>
          </>
        }
      />

      {!taskbar.installed && (
        <div className="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-md border border-warning/30 bg-warning/[0.07] px-3.5 py-2.5">
          <div className="flex items-start gap-2.5">
            <Icon name="warning" size={17} className="mt-0.5 text-warning" />
            <div>
              <p className="text-title-sm text-tertiary">Taskbar styling is unavailable</p>
              <p className="mt-0.5 text-[11px] text-on-surface-variant/70">Install TranslucentTB to control blur, acrylic, clear, and opaque taskbar surfaces. The preview stays available.</p>
            </div>
          </div>
          <Button size="sm" icon="open_in_new" onClick={() => execute("open_uri", { uri: "ms-windows-store://pdp/?productid=9N4T4H0K4N4K" }, { refresh: false })}>
            Open Microsoft Store
          </Button>
        </div>
      )}

      {taskbar.installed && !taskbar.editable && (
        <div className="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-md border border-outline-variant/60 bg-surface-low px-3.5 py-2.5">
          <div className="flex items-start gap-2.5">
            <Icon name="info" size={17} className="mt-0.5 text-primary" />
            <div>
              <p className="text-title-sm text-on-surface">TranslucentTB is installed but its settings file is missing</p>
              <p className="mt-0.5 text-[11px] text-on-surface-variant/70">{taskbar.detail}</p>
            </div>
          </div>
          <Button size="sm" icon="rocket_launch" onClick={launch}>
            Launch TranslucentTB
          </Button>
        </div>
      )}

      {!nativeAlignment && (
        <div className="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-md border border-primary/25 bg-primary/[0.05] px-3.5 py-2.5">
          <div className="flex items-start gap-2.5">
            <Icon name="info" size={17} className="mt-0.5 text-primary" />
            <div>
              <p className="text-title-sm text-on-surface">Native centering needs Windows 11</p>
              <p className="mt-0.5 text-[11px] text-on-surface-variant/70">
                {taskbar.alignmentInfo?.reason ?? "This Windows build does not expose TaskbarAl. The custom dock below is fully editable instead."}
              </p>
            </div>
          </div>
          <Button size="sm" icon="open_in_new" onClick={() => execute("open_uri", { uri: "ms-settings:taskbar" }, { success: "Opened Windows taskbar settings", refresh: false })}>
            Windows settings
          </Button>
        </div>
      )}

      {result && (
        <div
          className={cx(
            "mt-4 rounded-md border px-3.5 py-2.5",
            result.verified ? "border-success/30 bg-success/[0.06]" : "border-warning/35 bg-warning/[0.06]",
          )}
        >
          <div className="flex flex-wrap items-start justify-between gap-2">
            <div className="flex items-start gap-2.5">
              <Icon name={result.verified ? "check_circle" : "warning"} size={17} className={cx("mt-0.5", result.verified ? "text-success" : "text-warning")} />
              <div>
                <p className="text-title-sm text-on-surface">
                  {result.state === "verified" ? "Applied and read back from TranslucentTB" : result.state === "saved" ? "Saved; TranslucentTB restart is pending" : "Partially applied"}
                </p>
                <p className="mt-0.5 text-[11px] leading-4 text-on-surface-variant/70">
                  Desktop {result.style} · alpha {result.alpha} · file readback {result.verified ? "matches" : "differs"} · pixel check{" "}
                  {result.pixelCheck?.available ? (result.pixelCheck.changed ? "changed" : "unchanged (taskbar may be hidden)") : "unavailable"}
                </p>
                {result.alignment && (
                  <p className="mt-1 text-[11px] leading-4 text-on-surface-variant/70">
                    Alignment: {result.alignment.supported ? (result.alignment.applied ? `saved as ${result.alignment.requested}` : "not applied") : "unsupported on this Windows build"}
                  </p>
                )}
                {result.dock && !result.dock.applied && (
                  <p className="mt-1 text-[11px] leading-4 text-warning">Custom dock: {result.dock.error ?? "not applied"}</p>
                )}
              </div>
            </div>
            <div className="flex gap-2">
              <Badge tone={result.verified ? "success" : "warning"}>{result.state}</Badge>
              <Badge tone="neutral">readback</Badge>
            </div>
          </div>
        </div>
      )}

      <div className="mt-4 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
        <div className="min-w-0 space-y-4">
          <Panel className="overflow-hidden">
            <PanelHeader
              title="Taskbar preview"
              hint="The surface, alignment, and accent match the values that will be written."
              icon="view_agenda"
              action={<Badge tone={canEdit ? "cyan" : "warning"}>{canEdit ? "Preview · live intent" : "Preview only"}</Badge>}
            />
            <div className="p-3">
              <DesktopPreview
                wallpaper={activeWallpaper}
                accent={color}
                resolution={data.status.resolution}
                taskbar={{ enabled: preview.taskbar, style, alignment, color, showSearch: preview.search, showWidgets: preview.widgets }}
                start={{ open: false, layout: "grid", pinned: start.pinned, suggestions: start.suggestionsEnabled }}
                widgets={{ enabled: false }}
                hud={false}
                cursor={{ enabled: true, color }}
              />
            </div>
            <div className="flex flex-wrap items-center gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <span className="label-caps text-[9px]">Preview options</span>
              <div className="ml-auto flex flex-wrap items-center gap-2">
                {[
                  { key: "taskbar" as const, label: "Taskbar" },
                  { key: "search" as const, label: "Search" },
                  { key: "widgets" as const, label: "Widgets" },
                ].map((entry) => (
                  <label key={entry.key} className="flex cursor-pointer items-center gap-1.5 text-[10.5px] text-on-surface-variant/75">
                    <input
                      type="checkbox"
                      checked={preview[entry.key]}
                      onChange={(event) => setPreview((current) => ({ ...current, [entry.key]: event.target.checked }))}
                      className="h-3 w-3 accent-[#22D3EE]"
                    />
                    {entry.label}
                  </label>
                ))}
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Surface material" hint="TranslucentTB desktop appearance presets." icon="layers" />
            <div className="grid grid-cols-2 gap-2 p-3 lg:grid-cols-4">
              {styles.map((entry) => (
                <button
                  key={entry.value}
                  type="button"
                  onClick={() => setStyle(entry.value)}
                  aria-pressed={style === entry.value}
                  disabled={!canEdit}
                  className={cx(
                    "focus-ring rounded-md border p-2.5 text-left transition duration-100 disabled:cursor-not-allowed disabled:opacity-50",
                    style === entry.value ? "border-primary/60 bg-primary/[0.06] shadow-glow" : "border-outline-variant/60 bg-surface-lowest/40 hover:border-primary/30",
                  )}
                >
                  <span className="mb-2 flex h-10 items-end overflow-hidden rounded-sm border border-white/10 bg-[radial-gradient(120%_130%_at_12%_0%,rgba(232,84,110,0.55)_0%,rgba(34,211,238,0.22)_38%,#0C1315_72%,#070C0E_100%)] p-1">
                    <span className={cx("h-4 w-full rounded-[2px] border border-white/15", entry.swatch)} />
                  </span>
                  <span className="flex items-center justify-between gap-1">
                    <span className="text-[11.5px] font-semibold text-on-surface">{entry.label}</span>
                    {style === entry.value && <Icon name="check_circle" size={13} className="text-primary" filled />}
                  </span>
                  <span className="mt-0.5 block text-[9.5px] text-on-surface-variant/55">{entry.copy}</span>
                </button>
              ))}
            </div>
            <Divider />
            <div className="grid gap-4 p-3 sm:grid-cols-2">
              <ColorField label="Taskbar tint" value={color} onChange={setColor} disabled={!canEdit} />
              <Slider
                label="Tint alpha"
                value={alpha}
                min={0}
                max={255}
                onChange={setAlpha}
                format={(value) => `${value} / 255`}
                hint="Alpha is written as AARRGGBB. No fixed 70% value is forced."
                disabled={!canEdit}
              />
              <div className="space-y-1.5 sm:col-span-2">
                <span className="text-label-lg text-on-surface">Icon alignment</span>
                <Segmented
                  label="Taskbar icon alignment"
                  value={alignment}
                  onChange={setAlignment}
                  disabled={!canEdit || !nativeAlignment}
                  options={[
                    { value: "center", label: "Centered", icon: "align_horizontal_center" },
                    { value: "left", label: "Left", icon: "align_horizontal_left" },
                  ]}
                />
                <p className="text-[10px] text-outline">
                  {nativeAlignment
                    ? "Writes TaskbarAl and reads it back. Explorer may apply it immediately or after the next sign-in."
                    : "Windows 10 has no native centered-taskbar setting. This control is disabled; use the custom dock."}
                </p>
              </div>
            </div>
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <p className="text-[10px] text-on-surface-variant/60">
                TranslucentTB restarts after a successful write so the surface updates immediately.
              </p>
              <div className="flex gap-2">
                <Button size="sm" icon="restart_alt" disabled={!taskbar.installed || applying} loading={restoring === "previous"} onClick={() => restore("previous")}>
                  Restore previous
                </Button>
                <Button size="sm" variant="primary" icon="check" disabled={!canEdit} loading={applying} onClick={apply}>
                  Apply {style}
                </Button>
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Appearance contexts"
              hint="TranslucentTB appearance blocks. Disabled contexts keep the desktop surface."
              icon="holiday_village"
              action={<Badge tone="neutral">6 contexts</Badge>}
            />
            <div className="space-y-3 p-3">
              {contextOrder.filter((key) => key !== "desktop").map((key) => {
                const entry = contexts[key];
                return (
                  <div key={key} className="rounded-md border border-outline-variant/45 bg-surface-lowest/30 p-3">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <div className="flex items-center gap-2">
                        <ToggleRow
                          title={entry.label}
                          checked={entry.enabled}
                          onChange={(value) => updateContext(key, { enabled: value })}
                        />
                      </div>
                      <Badge tone={entry.enabled ? "cyan" : "muted"}>{entry.enabled ? "active" : "desktop"}</Badge>
                    </div>
                    <div className={cx("mt-2 grid gap-3 sm:grid-cols-[150px_minmax(0,1fr)]", !entry.enabled && "opacity-55")}>
                      <label className="space-y-1.5">
                        <span className="label-caps text-[9px] text-outline">Material</span>
                        <Select
                          value={entry.accent}
                          disabled={!canEdit || !entry.enabled}
                          aria-label={`${entry.label} material`}
                          onChange={(event) => updateContext(key, { accent: event.target.value })}
                        >
                          {["blur", "acrylic", "clear", "opaque", "normal"].map((accent) => (
                            <option key={accent} value={accent}>
                              {accent}
                            </option>
                          ))}
                        </Select>
                      </label>
                      <ColorField
                        label="Tint"
                        value={entry.color}
                        disabled={!canEdit || !entry.enabled}
                        onChange={(value) => updateContext(key, { color: value })}
                      />
                      <div className="sm:col-span-2">
                        <Slider
                          label="Alpha"
                          value={entry.alpha}
                          min={0}
                          max={255}
                          disabled={!canEdit || !entry.enabled}
                          onChange={(value) => updateContext(key, { alpha: value })}
                          format={(value) => `${value} / 255`}
                        />
                      </div>
                      <div className="sm:col-span-2">
                        <Slider
                          label="Blur radius"
                          value={entry.blurRadius}
                          min={0}
                          max={30}
                          disabled={!canEdit || !entry.enabled || (entry.accent !== "blur" && entry.accent !== "acrylic")}
                          onChange={(value) => updateContext(key, { blurRadius: value })}
                          format={(value) => `${value} px`}
                          hint="Written as blur_radius. Used by the blur and acrylic materials."
                        />
                      </div>
                      <div className="flex flex-wrap gap-4 sm:col-span-2">
                        <ToggleRow title="Peeking windows" checked={entry.showPeek} onChange={(value) => updateContext(key, { showPeek: value })} />
                        <ToggleRow title="Surface line" checked={entry.showLine} onChange={(value) => updateContext(key, { showLine: value })} />
                      </div>
                    </div>
                  </div>
                );
              })}
            </div>
            <div className="flex items-center justify-between border-t border-outline-variant/40 px-3 py-2.5">
              <p className="text-[10px] text-on-surface-variant/60">Comments in TranslucentTB's settings file are preserved.</p>
              <Button size="sm" variant="danger" icon="history" disabled={!taskbar.installed || restoring !== ""} loading={restoring === "windows"} onClick={() => restore("windows")}>
                Restore Windows default
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Custom dock"
              hint="The ShellHost dock is the real centered taskbar alternative on Windows 10 and 11."
              icon="dock"
              action={<StatusDot tone={shell.running ? "success" : shell.available ? "warning" : "danger"} pulse={shell.running} />}
            />
            <div className="grid gap-4 p-3 sm:grid-cols-2">
              <label className="space-y-1.5">
                <span className="text-label-lg text-on-surface">Position</span>
                <Segmented
                  label="Dock position"
                  value={dock.position as "bottom" | "top" | "left" | "right"}
                  onChange={(value) => setDock((current) => ({ ...current, position: value }))}
                  options={[
                    { value: "bottom", label: "Bottom" },
                    { value: "top", label: "Top" },
                    { value: "left", label: "Left" },
                    { value: "right", label: "Right" },
                  ]}
                />
              </label>
              <Slider
                label="Icon size"
                value={dock.iconSize}
                min={28}
                max={72}
                step={2}
                onChange={(value) => setDock((current) => ({ ...current, iconSize: value }))}
                format={(value) => `${value}px`}
              />
              <Slider
                label="Dock opacity"
                value={Math.round(dock.opacity * 100)}
                min={20}
                max={100}
                onChange={(value) => setDock((current) => ({ ...current, opacity: value / 100 }))}
                format={(value) => `${value}%`}
              />
              <div className="space-y-1.5">
                <ToggleRow title="Dock enabled" checked={dock.enabled} onChange={(value) => setDock((current) => ({ ...current, enabled: value }))} />
                <ToggleRow title="Magnification" checked={dock.magnify} onChange={(value) => setDock((current) => ({ ...current, magnify: value }))} />
              </div>
            </div>
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <p className="text-[10px] leading-4 text-on-surface-variant/60">
                {shell.available ? shell.detail : "ShellHost is not built or installed. Build src\\Teshii.ShellHost or reinstall Studio."}
              </p>
              <div className="flex gap-2">
                <Button size="sm" icon="open_in_new" disabled={!shell.available} onClick={() => execute("shell_launchpad", {}, { success: "Launchpad toggled" })}>
                  Launchpad
                </Button>
                <Button size="sm" variant="primary" icon="check" disabled={!canEdit || applying} loading={applying} onClick={apply}>
                  Apply dock
                </Button>
              </div>
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader
              title="Desktop shell"
              hint="Native ShellHost modules. Toggles apply immediately and the host keeps running when Studio closes."
              icon="desktop_windows"
              action={<StatusDot tone={shell.running ? "success" : shell.available ? "warning" : "danger"} pulse={shell.running} />}
            />
            <div className="space-y-0 px-3 py-1">
              {[
                { key: "nowPlaying" as const, label: "Now Playing", hint: "GSMTC metadata, artwork and transport" },
                { key: "spectrum" as const, label: "Audio Spectrum", hint: "WASAPI loopback FFT bars" },
                { key: "dock" as const, label: "Dock", hint: "Pinned and running applications" },
                { key: "topBar" as const, label: "Menu bar", hint: "Active app, media, clock and status" },
                { key: "launchpad" as const, label: "Launchpad", hint: "Searchable Start-menu catalog" },
              ].map((module) => {
                const state = shell.modules?.[module.key];
                return (
                  <ToggleRow
                    key={module.key}
                    title={module.label}
                    description={`${module.hint}${state?.enabled ? state.visible ? " · visible" : " · enabled" : ""}`}
                    checked={Boolean(state?.enabled)}
                    disabled={!shell.available || moduleBusy !== ""}
                    onChange={(value) => toggleModule(module.key, module.label, value)}
                  />
                );
              })}
              <ToggleRow
                title="Start with Windows"
                description="Writes the current-user Startup shortcut; no service or elevation."
                checked={Boolean(shell.autostart?.enabled)}
                disabled={!shell.available || hostBusy !== ""}
                onChange={toggleHostAutostart}
              />
            </div>
            <div className="grid grid-cols-2 gap-2 border-t border-outline-variant/40 p-3">
              <Button size="sm" icon="apps" disabled={!shell.available} onClick={() => execute("shell_launchpad", {}, { success: "Launchpad toggled" })}>
                Open Launchpad
              </Button>
              <Button size="sm" icon="restart_alt" disabled={!shell.available || hostBusy !== ""} loading={hostBusy === "shell_restart"} onClick={() => hostAction("shell_restart")}>
                Restart host
              </Button>
              <Button
                size="sm"
                variant="outline"
                icon="stop_circle"
                className="col-span-2"
                disabled={!shell.running || hostBusy !== ""}
                loading={hostBusy === "shell_stop"}
                onClick={() => hostAction("shell_stop")}
              >
                Stop host
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="macOS-inspired presets"
              hint="Applies the real dock, menu bar, widgets and Launchpad through ShellHost."
              icon="auto_awesome"
              action={<Badge tone="cyan">live</Badge>}
            />
            <div className="space-y-2 p-3">
              {(shell.presets ?? []).map((preset) => (
                <div key={preset.id} className="rounded-md border border-outline-variant/45 bg-surface-lowest/30 p-2.5">
                  <div className="flex items-center justify-between gap-2">
                    <p className="text-[11.5px] font-semibold text-on-surface">{preset.name}</p>
                    <Button
                      size="sm"
                      icon="play_arrow"
                      loading={presetApplying === preset.id}
                      disabled={!shell.available || presetApplying !== ""}
                      onClick={() => applyPreset(preset)}
                    >
                      Apply
                    </Button>
                  </div>
                  <p className="mt-1 text-[10px] leading-4 text-on-surface-variant/65">{preset.description}</p>
                </div>
              ))}
              {(!shell.presets || shell.presets.length === 0) && (
                <p className="text-[11px] text-on-surface-variant/60">No presets were reported by the backend.</p>
              )}
            </div>
            <div className="border-t border-outline-variant/40 px-3 py-2.5">
              <div className="flex items-center justify-between text-[10.5px]">
                <span className="text-outline">Host</span>
                <span className={shell.running ? "text-success" : "text-warning"}>{shell.running ? `running · pid ${shell.pid ?? "?"}` : shell.available ? "stopped" : "missing"}</span>
              </div>
              <div className="mt-1 flex items-center justify-between text-[10.5px]">
                <span className="text-outline">Theme</span>
                <span className="text-on-surface-variant">{shell.theme}</span>
              </div>
              <div className="mt-1 flex items-center justify-between text-[10.5px]">
                <span className="text-outline">Dock</span>
                <span className="text-on-surface-variant">{shell.modules?.dock?.visible ? "visible" : shell.modules?.dock?.enabled ? "enabled" : "disabled"}</span>
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Integration status"
              hint="Detected from the installed package and its settings path."
              icon="sensors"
              action={<StatusDot tone={taskbar.installed ? (taskbar.running ? "success" : "warning") : "danger"} pulse={taskbar.running} />}
            />
            <div className="space-y-2 p-3 text-[11px]">
              {[
                ["Package", taskbar.kind === "store" ? "Microsoft Store" : taskbar.installed ? "Standalone" : "Not found"],
                ["Process", taskbar.running ? "Running" : "Not running"],
                ["Settings", taskbar.settingsPath ? "Available" : "Not written"],
                ["Version", taskbar.version ?? "Unknown"],
                ["Windows", taskbar.alignmentInfo ? `build ${taskbar.alignmentInfo.build}` : "Unknown"],
                ["Snapshot", taskbar.journal?.exists ? "saved" : "not yet created"],
              ].map(([label, value]) => (
                <div key={label} className="flex items-center justify-between gap-2 border-b border-outline-variant/30 pb-1.5 last:border-0 last:pb-0">
                  <span className="text-outline">{label}</span>
                  <span className="truncate text-right text-on-surface-variant">{value}</span>
                </div>
              ))}
              {taskbar.settingsPath && (
                <div className="rounded-sm border border-outline-variant/40 bg-surface-lowest/40 p-2">
                  <p className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">Settings path</p>
                  <p className="mt-0.5 break-all font-mono text-[8.5px] leading-4 text-on-surface-variant/60">{taskbar.settingsPath}</p>
                </div>
              )}
              <div className="grid grid-cols-2 gap-2 pt-1">
                <Button size="sm" icon="rocket_launch" onClick={launch} disabled={!taskbar.launchTarget}>Launch</Button>
                <Button size="sm" icon="folder_open" onClick={() => execute("open_path", { path: taskbar.settingsPath ?? data.status.root }, { success: "Opened settings folder" })}>
                  Folder
                </Button>
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Windows accent" hint="Native colorization values; no extra hook required." icon="color_lens" />
            <div className="p-3">
              <div className="flex items-center gap-2.5">
                <span className="h-8 w-14 rounded-sm border border-white/10" style={{ background: themeAccent }} />
                <div className="min-w-0 flex-1">
                  <p className="text-[11.5px] text-on-surface">{settings.theme} accent</p>
                  <p className="font-mono text-[9px] text-outline">{themeAccent}</p>
                </div>
                <Badge tone="cyan">DWM</Badge>
              </div>
              <p className="mt-2 text-[10.5px] leading-4 text-on-surface-variant/60">
                Writes AccentColor, ColorizationColor, and transparency settings for Start, taskbar, and shell surfaces.
              </p>
              <Button size="sm" variant="primary" icon="colorize" className="mt-3 w-full" loading={windowsAccentLoading} onClick={applyWindowsAccent}>
                Sync Windows accent
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Preview layers" icon="visibility" />
            <div className="divide-y divide-outline-variant/40 px-3">
              <ToggleRow title="Show taskbar" checked={preview.taskbar} onChange={(value) => setPreview((current) => ({ ...current, taskbar: value }))} />
              <ToggleRow title="Search field" checked={preview.search} onChange={(value) => setPreview((current) => ({ ...current, search: value }))} />
              <ToggleRow title="Widgets icon" checked={preview.widgets} onChange={(value) => setPreview((current) => ({ ...current, widgets: value }))} />
            </div>
          </Panel>

          <div className="rounded-md border border-outline-variant/50 bg-surface-low/40 p-3">
            <div className="flex items-start gap-2">
              <Icon name="info" size={14} className="mt-0.5 text-outline" />
              <p className="text-[10px] leading-4 text-on-surface-variant/60">
                The first apply writes a durable snapshot of the original TranslucentTB settings and TaskbarAl value. Restore previous is available even after restarting Studio or ShellHost.
              </p>
            </div>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
