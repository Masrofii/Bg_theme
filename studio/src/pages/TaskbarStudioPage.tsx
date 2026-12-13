import { useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Divider } from "../components/ui/Surface";
import { Button } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { ColorField, Segmented, ToggleRow } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { DesktopPreview, type TaskbarAlign, type TaskbarStyle } from "../components/desktop/DesktopPreview";
import { isHex, cx } from "../lib/utils";

const styles: { value: TaskbarStyle; label: string; copy: string; swatch: string }[] = [
  { value: "acrylic", label: "Acrylic", copy: "Frosted desktop material", swatch: "bg-white/[0.16] backdrop-blur-md" },
  { value: "blur", label: "Blur", copy: "Translucent Gaussian blur", swatch: "bg-white/[0.07] backdrop-blur-sm" },
  { value: "clear", label: "Clear", copy: "Fully transparent shell", swatch: "border-dashed bg-transparent" },
  { value: "opaque", label: "Opaque", copy: "Solid obsidian surface", swatch: "bg-[#12191B]" },
];

export function TaskbarStudioPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const { taskbar, themes, settings, wallpapers, start } = data;
  const activeWallpaper = wallpapers.find((item) => item.applied) ?? wallpapers[0] ?? null;
  const themeAccent = themes.find((theme) => theme.name === settings.theme)?.accent ?? "#22D3EE";
  const initialStyle = (["blur", "acrylic", "clear", "opaque"] as const).includes(taskbar.accent as TaskbarStyle)
    ? (taskbar.accent as TaskbarStyle)
    : "acrylic";
  const [style, setStyle] = useState<TaskbarStyle>(initialStyle);
  const [alignment, setAlignment] = useState<TaskbarAlign>("center");
  const [color, setColor] = useState(isHex(taskbar.color ?? "") ? taskbar.color! : themeAccent);
  const [applying, setApplying] = useState(false);
  const [preview, setPreview] = useState({ search: true, widgets: true, taskbar: true });
  const [windowsAccentLoading, setWindowsAccentLoading] = useState(false);

  const canEdit = taskbar.installed && taskbar.editable;

  const apply = async () => {
    setApplying(true);
    await execute("taskbar_set", { style, color }, { success: `Taskbar style saved: ${style}` });
    setApplying(false);
  };

  const reset = async () => {
    setApplying(true);
    await execute("taskbar_set", { style: "default" }, { success: "Windows taskbar restored" });
    setApplying(false);
  };

  const launch = () => {
    if (!taskbar.launchTarget) {
      toast("TranslucentTB launch target was not found", "error");
      return;
    }
    execute("open_target", { target: taskbar.launchTarget }, { success: "Launching TranslucentTB" });
  };

  const applyWindowsAccent = async () => {
    setWindowsAccentLoading(true);
    await execute("start_accent_apply", { name: settings.theme }, { success: "Windows accent synchronized" });
    setWindowsAccentLoading(false);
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
        description="Compose the taskbar surface, then apply the style through TranslucentTB. Windows-native accent changes work even without the hook."
        actions={
          <>
            <Button icon="settings" onClick={() => execute("open_uri", { uri: "ms-settings:taskbar" }, { success: "Opened Windows taskbar settings", refresh: false })}>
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
              <div className="space-y-1.5">
                <span className="text-label-lg text-on-surface">Icon alignment</span>
                <Segmented
                  label="Taskbar icon alignment"
                  value={alignment}
                  onChange={setAlignment}
                  options={[
                    { value: "center", label: "Centered", icon: "align_horizontal_center" },
                    { value: "left", label: "Left", icon: "align_horizontal_left" },
                  ]}
                />
                <p className="text-[10px] text-outline">Preview control. Windows taskbar alignment is changed in Settings.</p>
              </div>
            </div>
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <p className="text-[10px] text-on-surface-variant/60">
                TranslucentTB restarts after a successful write so the surface updates immediately.
              </p>
              <div className="flex gap-2">
                <Button size="sm" icon="restart_alt" disabled={!taskbar.installed || applying} loading={applying} onClick={reset}>
                  Reset to default
                </Button>
                <Button size="sm" variant="primary" icon="check" disabled={!canEdit} loading={applying} onClick={apply}>
                  Apply {style}
                </Button>
              </div>
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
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
                Studio never reports a taskbar change unless TranslucentTB accepted the write and restarted. If the settings schema changes, the action fails instead of guessing.
              </p>
            </div>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
