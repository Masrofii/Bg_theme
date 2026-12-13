import { useMemo, useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Divider } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { Segmented, ToggleRow } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { DesktopPreview } from "../components/desktop/DesktopPreview";
import { isTauri, pickFile } from "../lib/bridge";
import { cx } from "../lib/utils";

export function StartMenuStudioPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const { start, themes, settings, wallpapers, taskbar } = data;
  const activeWallpaper = wallpapers.find((item) => item.applied) ?? wallpapers[0] ?? null;
  const accent = themes.find((theme) => theme.name === settings.theme)?.accent ?? "#22D3EE";
  const [pins, setPins] = useState(start.pinned);
  const [layout, setLayout] = useState<"grid" | "list">(start.layout);
  const [suggestions, setSuggestions] = useState(start.suggestionsEnabled);
  const [showRecent, setShowRecent] = useState(start.showRecent);
  const [saving, setSaving] = useState(false);
  const [accentLoading, setAccentLoading] = useState(false);

  const dirtyPins = useMemo(() => JSON.stringify(pins.map((pin) => pin.name)) !== JSON.stringify(start.pinned.map((pin) => pin.name)), [pins, start.pinned]);

  const move = (index: number, direction: -1 | 1) => {
    const target = index + direction;
    if (target < 0 || target >= pins.length) return;
    setPins((current) => {
      const next = [...current];
      [next[index], next[target]] = [next[target], next[index]];
      return next;
    });
  };

  const removePin = (index: number) => {
    setPins((current) => current.filter((_, i) => i !== index));
  };

  const savePins = async () => {
    setSaving(true);
    await execute("start_pins_save", { pinned: pins, layout }, { success: "Start pins saved" });
    setSaving(false);
  };

  const addPin = async () => {
    if (!isTauri) {
      toast("Adding apps needs the desktop app", "info", "Use the pinned.json file or run the Tauri build to add an app through the native picker.");
      return;
    }
    const path = await pickFile("app");
    if (!path) return;
    const name = path.split(/[\\/]/).pop()?.replace(/\.(exe|lnk|bat|cmd)$/i, "") ?? "New app";
    setPins((current) => [...current, { name, target: path, args: "", kind: "path", icon: "" }]);
    toast("App added to the draft", "success", "Save the pin order to write pinned.json.");
  };

  const saveStartSettings = async (nextSuggestions = suggestions, nextRecent = showRecent) => {
    setSuggestions(nextSuggestions);
    setShowRecent(nextRecent);
    await execute("start_set", { suggestionsEnabled: nextSuggestions, showRecent: nextRecent }, { success: "Windows Start preferences updated" });
  };

  const applyAccent = async () => {
    setAccentLoading(true);
    await execute("start_accent_apply", { name: settings.theme }, { success: "Start + taskbar accent applied" });
    setAccentLoading(false);
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone="cyan" pulse />
            {pins.length} pinned · {start.startScriptAvailable ? "Teshii Start available" : "Teshii Start script missing"}
          </>
        }
        title="Start Menu Studio"
        description="Arrange pinned apps, preview grid or list density, and control the Windows accent and suggestion feed from one place."
        actions={
          <>
            <Button icon="play_arrow" onClick={() => execute("start_show", {}, { success: "Opening Teshii Start menu", refresh: false })}>
              Open Start
            </Button>
            <Button icon="palette" loading={accentLoading} onClick={applyAccent}>
              Apply accent
            </Button>
            <Button variant="primary" icon="save" loading={saving} disabled={!dirtyPins} onClick={savePins}>
              Save pinned order
            </Button>
          </>
        }
      />

      <div className="mt-5 grid gap-4 xl:grid-cols-[minmax(0,1fr)_336px]">
        <div className="min-w-0 space-y-4">
          <Panel className="overflow-hidden">
            <PanelHeader
              title="Live Start preview"
              hint="Uses the actual pinned.json entries and Windows accent value."
              icon="grid_view"
              action={<Badge tone="cyan">Interactive preview</Badge>}
            />
            <div className="flex justify-center bg-[radial-gradient(circle_at_50%_120%,#12262C_0%,#0A1012_55%,#070C0E_100%)] p-3 sm:p-6">
              <div className="w-full max-w-[760px]">
                <DesktopPreview
                  wallpaper={activeWallpaper}
                  accent={accent}
                  resolution={data.status.resolution}
                  taskbar={{ enabled: true, style: "acrylic", alignment: "center", color: accent, showSearch: true, showWidgets: false }}
                  start={{ open: true, layout, pinned: pins, suggestions }}
                  widgets={{ enabled: false }}
                  hud={false}
                  compact
                />
              </div>
            </div>
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <div className="flex items-center gap-2">
                <span className="label-caps text-[9px]">Layout</span>
                <Segmented
                  label="Start menu layout"
                  value={layout}
                  onChange={setLayout}
                  options={[
                    { value: "grid", label: "Grid", icon: "grid_view" },
                    { value: "list", label: "List", icon: "view_list" },
                  ]}
                />
              </div>
              <p className="font-mono text-[9px] text-outline">Layout is a preview-only preference in this build.</p>
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Pinned applications"
              hint="Changes are staged until you save the order."
              icon="push_pin"
              action={
                <div className="flex items-center gap-1.5">
                  {dirtyPins && <Badge tone="warning" dot>Unsaved</Badge>}
                  <Button size="sm" icon="add" onClick={addPin}>Add app</Button>
                </div>
              }
            />
            <div className="divide-y divide-outline-variant/40">
              {pins.map((pin, index) => (
                <div key={`${pin.name}-${index}`} className="flex items-center gap-2.5 px-3 py-2">
                  <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-sm border border-outline-variant/50 bg-surface-high text-on-surface-variant/80">
                    <Icon name="apps" size={15} />
                  </span>
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-title-sm text-on-surface">{pin.name}</p>
                    <p className="truncate font-mono text-[9px] text-outline" title={pin.target}>{pin.target || "No target"}</p>
                  </div>
                  <Badge tone="muted">{pin.kind || "path"}</Badge>
                  <div className="flex items-center gap-0.5">
                    <IconButton icon="arrow_upward" label={`Move ${pin.name} up`} size={14} onClick={() => move(index, -1)} disabled={index === 0} />
                    <IconButton icon="arrow_downward" label={`Move ${pin.name} down`} size={14} onClick={() => move(index, 1)} disabled={index === pins.length - 1} />
                    <IconButton icon="close" label={`Remove ${pin.name}`} size={14} onClick={() => removePin(index)} />
                  </div>
                </div>
              ))}
              {pins.length === 0 && (
                <div className="px-4 py-8 text-center">
                  <p className="text-title-sm text-on-surface">No pinned apps</p>
                  <p className="mt-1 text-body-sm text-outline">Add an app or restore entries in pinned.json.</p>
                </div>
              )}
            </div>
            <div className="flex items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <button
                type="button"
                onClick={() => execute("open_path", { path: `${data.status.root}\\pinned.json` }, { success: "Opened pinned.json" })}
                className="focus-ring flex items-center gap-1.5 font-mono text-[9px] uppercase tracking-[0.08em] text-primary hover:underline"
              >
                <Icon name="edit_note" size={13} /> Open pinned.json
              </button>
              <div className="flex items-center gap-2">
                <Button size="sm" icon="undo" disabled={!dirtyPins} onClick={() => setPins(start.pinned)}>Discard</Button>
                <Button size="sm" variant="primary" icon="save" loading={saving} disabled={!dirtyPins} onClick={savePins}>Save order</Button>
              </div>
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader title="Windows Start" hint="Real shell preferences, applied immediately." icon="tune" />
            <div className="divide-y divide-outline-variant/40 px-3">
              <ToggleRow
                title="Show suggestions"
                description="Controls ContentDeliveryManager and Start tracking values. Explorer may need a restart."
                checked={suggestions}
                onChange={(value) => saveStartSettings(value)}
              />
              <ToggleRow
                title="Show recent items"
                description="Start_TrackDocs and Start_TrackProgs under Explorer\\Advanced."
                checked={showRecent}
                onChange={(value) => saveStartSettings(suggestions, value)}
              />
            </div>
            <div className="p-3">
              <div className="flex items-center gap-2">
                <span className="h-6 w-10 rounded-sm border border-white/10" style={{ background: accent }} />
                <div className="min-w-0 flex-1">
                  <p className="text-[11px] text-on-surface">Accent follows {settings.theme}</p>
                  <p className="font-mono text-[9px] text-outline">{accent}</p>
                </div>
                <Badge tone={settings.startAccent ? "success" : "muted"} dot={settings.startAccent}>{settings.startAccent ? "Synced" : "Manual"}</Badge>
              </div>
              <Button size="sm" variant="outline" icon="colorize" className="mt-3 w-full" loading={accentLoading} onClick={applyAccent}>
                Re-apply Start accent
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Start script" hint="TeshiiStart.ps1 powers the pinned Start replacement." icon="terminal" />
            <div className="space-y-2 p-3 text-[11px]">
              <div className="flex items-center justify-between">
                <span className="text-outline">Script</span>
                <span className={start.startScriptAvailable ? "text-success" : "text-warning"}>{start.startScriptAvailable ? "Available" : "Missing"}</span>
              </div>
              <div className="flex items-center justify-between">
                <span className="text-outline">Pinned entries</span>
                <span className="font-mono text-on-surface-variant">{pins.length}</span>
              </div>
              <div className="flex items-center justify-between">
                <span className="text-outline">Suggestions</span>
                <span className="text-on-surface-variant">{suggestions ? "Enabled" : "Hidden"}</span>
              </div>
              <div className="flex items-center justify-between">
                <span className="text-outline">Recent items</span>
                <span className="text-on-surface-variant">{showRecent ? "Enabled" : "Hidden"}</span>
              </div>
              <Divider className="my-1" />
              <div className="grid grid-cols-2 gap-2">
                <Button size="sm" icon="play_arrow" onClick={() => execute("start_show", {}, { success: "Opening Teshii Start", refresh: false })}>Open</Button>
                <Button size="sm" icon="settings" onClick={() => execute("open_uri", { uri: "ms-settings:personalization-start" }, { refresh: false })}>Settings</Button>
              </div>
            </div>
          </Panel>

          <div className={cx("rounded-md border p-3", taskbar.installed ? "border-outline-variant/50 bg-surface-low/40" : "border-warning/25 bg-warning/[0.05]")}>
            <div className="flex items-start gap-2">
              <Icon name="info" size={14} className={cx("mt-0.5", taskbar.installed ? "text-outline" : "text-warning")} />
              <p className="text-[10px] leading-4 text-on-surface-variant/60">
                {taskbar.installed
                  ? "Start and taskbar accent both use the Windows colorization API. Pinned app order is written to the Teshii Start menu file, not Windows 11's own pinned layout."
                  : "TranslucentTB is not installed; accent changes still apply through Windows, but taskbar surface styling is unavailable."}
              </p>
            </div>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
