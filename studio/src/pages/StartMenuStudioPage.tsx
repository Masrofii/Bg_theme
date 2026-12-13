import { useEffect, useMemo, useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Divider } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { Segmented, Slider, ToggleRow, Select } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { DesktopPreview } from "../components/desktop/DesktopPreview";
import { isTauri, pickFile } from "../lib/bridge";
import { cx } from "../lib/utils";
import type { ShellStartPin } from "../lib/types";

interface CatalogApp {
  id: string;
  displayName: string;
  launchKind: string;
  launchTarget: string;
  iconSource?: string | null;
  category?: string | null;
}

interface CatalogResult {
  apps: CatalogApp[];
  total: number;
}

export function StartMenuStudioPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const { start, themes, settings, wallpapers, shell } = data;
  const activeWallpaper = wallpapers.find((item) => item.applied) ?? wallpapers[0] ?? null;
  const accent = themes.find((theme) => theme.name === settings.theme)?.accent ?? "#22D3EE";
  const live = shell.start;
  const [pins, setPins] = useState<ShellStartPin[]>(live?.pins ?? []);
  const [suggestions, setSuggestions] = useState(start.suggestionsEnabled);
  const [showRecent, setShowRecent] = useState(start.showRecent);
  const [busy, setBusy] = useState("");
  const [accentLoading, setAccentLoading] = useState(false);
  const [query, setQuery] = useState("");
  const [catalog, setCatalog] = useState<CatalogResult | null>(null);
  const [hotkeyDraft, setHotkeyDraft] = useState(live?.hotkey ?? "Ctrl+Alt+Shift+S");
  const [hotkeyBusy, setHotkeyBusy] = useState(false);

  useEffect(() => {
    setPins(live?.pins ?? []);
  }, [live?.pins]);

  useEffect(() => {
    setHotkeyDraft(live?.hotkey ?? "Ctrl+Alt+Shift+S");
  }, [live?.hotkey]);

  const layout = live?.layout ?? "grid";
  const previewLayout = layout === "list" ? "list" : "grid";
  const previewPins = useMemo(
    () =>
      pins.map((pin) => ({
        name: pin.name,
        target: pin.target,
        args: "",
        kind: pin.kind,
        icon: pin.iconPath ?? "",
      })),
    [pins],
  );
  const dirtyOrder = useMemo(
    () => JSON.stringify(pins.map((pin) => `${pin.id}:${pin.target}`)) !== JSON.stringify((live?.pins ?? []).map((pin) => `${pin.id}:${pin.target}`)),
    [pins, live?.pins],
  );

  const move = (index: number, direction: -1 | 1) => {
    const target = index + direction;
    if (target < 0 || target >= pins.length) return;
    setPins((current) => {
      const next = [...current];
      [next[index], next[target]] = [next[target], next[index]];
      return next;
    });
  };

  const patchStart = async (patch: Record<string, unknown>, success: string) => {
    setBusy("patch");
    await execute("shell_patch", { patch: { start: patch } }, { success, refresh: true });
    setBusy("");
  };

  const saveOrder = async () => {
    setBusy("save");
    await execute(
      "shell_patch",
      {
        patch: {
          start: {
            pins: pins.map((pin) => ({
              id: pin.id,
              name: pin.name,
              target: pin.target,
              kind: pin.kind,
              iconPath: pin.iconPath ?? null,
            })),
          },
        },
      },
      { success: "Start pin order saved to the live ShellHost configuration", refresh: true },
    );
    setBusy("");
  };

  const launchPin = async (pin: ShellStartPin) => {
    setBusy(`launch:${pin.id}`);
    const result = await execute<{ launched: boolean }>(
      "start_launch",
      { name: pin.name, target: pin.target },
      { success: `Launch request sent to ${pin.name}`, refresh: false },
    );
    if (!result?.launched) {
      toast("Launch failed", "error", `${pin.name} did not report a successful launch.`);
    }
    setBusy("");
  };

  const removePin = async (pin: ShellStartPin) => {
    setBusy(`remove:${pin.id}`);
    await execute("start_unpin", { id: pin.id, target: pin.target }, { success: `${pin.name} unpinned`, refresh: true });
    setBusy("");
  };

  const addPin = async () => {
    if (!isTauri) {
      toast("Adding apps needs the desktop app", "info", "Use Pin from installed apps below, or run the Tauri build for the native file picker.");
      return;
    }
    const path = await pickFile("app");
    if (!path) return;
    const name = path.split(/[\\/]/).pop()?.replace(/\.(exe|lnk|bat|cmd|msc)$/i, "") ?? "New app";
    setBusy("add");
    await execute(
      "start_pin",
      { id: path, name, target: path, kind: "shortcut", iconPath: path },
      { success: `${name} pinned to the live Start menu`, refresh: true },
    );
    setBusy("");
  };

  const searchCatalog = async () => {
    setBusy("catalog");
    const result = await execute<CatalogResult>("start_catalog", { query, limit: 24 }, { refresh: false, silent: true });
    if (result) setCatalog(result);
    else toast("Catalog unavailable", "error", "ShellHost could not search the installed application catalog.");
    setBusy("");
  };

  const pinCatalogApp = async (app: CatalogApp) => {
    setBusy(`pin:${app.id}`);
    await execute(
      "start_pin",
      {
        id: app.id,
        name: app.displayName,
        target: app.launchTarget,
        kind: app.launchKind,
        iconPath: app.iconSource ?? "",
      },
      { success: `${app.displayName} pinned to the live Start menu`, refresh: true },
    );
    setBusy("");
  };

  const openStart = async () => {
    setBusy("show");
    const result = await execute<{ visible: boolean }>("shell_start", {}, { refresh: true });
    if (result?.visible) toast("Teshii Start is open on the desktop", "success");
    setBusy("");
  };

  const closeStart = async () => {
    setBusy("hide");
    await execute("shell_start_hide", {}, { success: "Teshii Start menu closed", refresh: true });
    setBusy("");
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

  const applyHotkey = async () => {
    setHotkeyBusy(true);
    const applied = await execute("shell_patch", { patch: { start: { hotkey: hotkeyDraft } } }, { refresh: false, silent: true });
    if (!applied) {
      setHotkeyBusy(false);
      return;
    }
    const status = await execute<{ start?: { hotkeyRegistered?: boolean } }>("shell_status", {}, { refresh: true, silent: true });
    const registered = Boolean(status?.start?.hotkeyRegistered);
    toast(
      registered ? `${hotkeyDraft} registered` : `${hotkeyDraft} is not available`,
      registered ? "success" : "error",
      registered
        ? "Windows accepted the gesture; it now opens Teshii Start from any app."
        : "Another application already owns this gesture. Pick a different combination.",
    );
    setHotkeyBusy(false);
  };

  const hostReady = Boolean(shell.available && live);
  const layoutDisabled = !hostReady || busy !== "";

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={live?.visible ? "success" : hostReady ? "cyan" : "warning"} pulse={Boolean(live?.visible)} />
            {live?.visible ? "Start menu visible on the desktop" : hostReady ? `Hosted by ShellHost · ${pins.length} pinned` : "ShellHost Start state unavailable"}
          </>
        }
        title="Start Menu Studio"
        description="Arrange the real Teshii Start menu hosted in ShellHost: pin installed applications, change its live layout and open it on the Windows desktop."
        actions={
          <>
            <Button icon="play_arrow" disabled={!hostReady || busy !== ""} loading={busy === "show"} onClick={openStart}>
              Open Start
            </Button>
            <Button icon="close" variant="outline" disabled={!live?.visible || busy !== ""} loading={busy === "hide"} onClick={closeStart}>
              Close
            </Button>
            <Button variant="primary" icon="save" loading={busy === "save"} disabled={!dirtyOrder || busy !== ""} onClick={saveOrder}>
              Save pin order
            </Button>
          </>
        }
      />

      {!hostReady && (
        <div className="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-md border border-warning/30 bg-warning/[0.07] px-3.5 py-2.5">
          <div className="flex items-start gap-2.5">
            <Icon name="warning" size={17} className="mt-0.5 text-warning" />
            <div>
              <p className="text-title-sm text-tertiary">ShellHost is not reporting Start state</p>
              <p className="mt-0.5 text-[11px] text-on-surface-variant/70">
                {shell.detail} Build src\Teshii.ShellHost or reinstall Teshii Studio; the legacy PowerShell Start panel is only a fallback.
              </p>
            </div>
          </div>
          <Button size="sm" icon="restart_alt" disabled={!shell.available} onClick={() => execute("shell_restart", {}, { success: "ShellHost restarted", refresh: true })}>
            Restart host
          </Button>
        </div>
      )}

      <div className="mt-5 grid gap-4 xl:grid-cols-[minmax(0,1fr)_336px]">
        <div className="min-w-0 space-y-4">
          <Panel className="overflow-hidden">
            <PanelHeader
              title="Layout"
              hint="These values are written to shell-host.json and applied to the open Start window immediately."
              icon="grid_view"
              action={<Badge tone={hostReady ? "cyan" : "warning"}>{hostReady ? "Live config" : "Read only"}</Badge>}
            />
            <div className="grid gap-3 p-3 lg:grid-cols-[minmax(0,1fr)_260px]">
              <div className="flex justify-center rounded-sm bg-[radial-gradient(circle_at_50%_120%,#12262C_0%,#0A1012_55%,#070C0E_100%)] p-3">
                <div className="w-full max-w-[640px]">
                  <DesktopPreview
                    wallpaper={activeWallpaper}
                    accent={accent}
                    resolution={data.status.resolution}
                    taskbar={{ enabled: true, style: "acrylic", alignment: "center", color: accent, showSearch: true, showWidgets: false }}
                    start={{ open: true, layout: previewLayout, pinned: previewPins, suggestions }}
                    widgets={{ enabled: false }}
                    hud={false}
                    compact
                  />
                </div>
              </div>
              <div className="space-y-3">
                <div className="space-y-1.5">
                  <span className="label-caps text-[9px]">Density</span>
                  <Segmented
                    label="Start menu layout"
                    value={layout}
                    disabled={layoutDisabled}
                    onChange={(value) => patchStart({ layout: value }, `Start layout set to ${value}`)}
                    options={[
                      { value: "grid", label: "Grid", icon: "grid_view" },
                      { value: "list", label: "List", icon: "view_list" },
                      { value: "compact", label: "Compact", icon: "view_compact" },
                    ]}
                  />
                </div>
                <Slider
                  label="Panel width"
                  value={Math.round(live?.width ?? 760)}
                  min={420}
                  max={1400}
                  step={20}
                  disabled={layoutDisabled}
                  onChange={(value) => patchStart({ width: value }, `Start width set to ${value}px`)}
                  format={(value) => `${value}px`}
                />
                <Slider
                  label="Panel height"
                  value={Math.round(live?.height ?? 640)}
                  min={360}
                  max={1100}
                  step={20}
                  disabled={layoutDisabled}
                  onChange={(value) => patchStart({ height: value }, `Start height set to ${value}px`)}
                  format={(value) => `${value}px`}
                />
                <Slider
                  label="Icon size"
                  value={Math.round(live?.iconSize ?? 42)}
                  min={24}
                  max={84}
                  step={2}
                  disabled={layoutDisabled}
                  onChange={(value) => patchStart({ iconSize: value }, `Start icon size set to ${value}px`)}
                  format={(value) => `${value}px`}
                />
                <Slider
                  label="Surface opacity"
                  value={Math.round((live?.opacity ?? 0.96) * 100)}
                  min={40}
                  max={100}
                  disabled={layoutDisabled}
                  onChange={(value) => patchStart({ opacity: value / 100 }, `Start opacity set to ${value}%`)}
                  format={(value) => `${value}%`}
                />
                <div className="space-y-1.5 border-t border-outline-variant/40 pt-3">
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-label-lg text-on-surface">Global hotkey</span>
                    <Badge tone={live?.hotkeyRegistered ? "success" : "warning"} dot>
                      {live?.hotkeyRegistered ? "registered with Windows" : "not registered"}
                    </Badge>
                  </div>
                  <div className="flex gap-2">
                    <Select
                      aria-label="Start hotkey"
                      value={hotkeyDraft}
                      disabled={layoutDisabled || hotkeyBusy}
                      onChange={(event) => setHotkeyDraft(event.target.value)}
                    >
                      {["Ctrl+Alt+Shift+S", "Ctrl+Alt+Shift+Space", "Ctrl+Shift+F12", "Ctrl+Alt+F12", "Ctrl+Alt+Shift+H"].map((gesture) => (
                        <option key={gesture} value={gesture}>{gesture}</option>
                      ))}
                      {!["Ctrl+Alt+Shift+S", "Ctrl+Alt+Shift+Space", "Ctrl+Shift+F12", "Ctrl+Alt+F12", "Ctrl+Alt+Shift+H"].includes(hotkeyDraft) && (
                        <option value={hotkeyDraft}>{hotkeyDraft}</option>
                      )}
                    </Select>
                    <Button
                      size="sm"
                      variant="primary"
                      icon="keyboard"
                      loading={hotkeyBusy}
                      disabled={layoutDisabled || hotkeyBusy || hotkeyDraft === live?.hotkey}
                      onClick={applyHotkey}
                    >
                      Register
                    </Button>
                  </div>
                  <p className="text-[10px] leading-4 text-on-surface-variant/60">
                    The host calls Windows RegisterHotKey and reads the result back. Ctrl+Alt+S was the old default but is commonly owned by other apps, so it is not offered.
                  </p>
                </div>
              </div>
            </div>
            <Divider />
            <div className="grid gap-x-4 px-3 py-1 sm:grid-cols-2">
              <ToggleRow
                title="Pinned apps"
                checked={live?.showPins ?? true}
                disabled={layoutDisabled}
                onChange={(value) => patchStart({ showPins: value }, `Pinned apps ${value ? "shown" : "hidden"}`)}
              />
              <ToggleRow
                title="All applications"
                checked={live?.showAllApps ?? true}
                disabled={layoutDisabled}
                onChange={(value) => patchStart({ showAllApps: value }, `All applications ${value ? "shown" : "hidden"}`)}
              />
              <ToggleRow
                title="Search"
                checked={live?.showSearch ?? true}
                disabled={layoutDisabled}
                onChange={(value) => patchStart({ showSearch: value }, `Start search ${value ? "shown" : "hidden"}`)}
              />
              <ToggleRow
                title="Clock"
                checked={live?.showClock ?? true}
                disabled={layoutDisabled}
                onChange={(value) => patchStart({ showClock: value }, `Start clock ${value ? "shown" : "hidden"}`)}
              />
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Pinned applications"
              hint="Removing and adding is immediate; use Save pin order after moving entries."
              icon="push_pin"
              action={
                <div className="flex items-center gap-1.5">
                  {dirtyOrder && <Badge tone="warning" dot>Unsaved order</Badge>}
                  <Button size="sm" icon="add" disabled={!hostReady || busy !== ""} onClick={addPin}>Add app</Button>
                </div>
              }
            />
            <div className="divide-y divide-outline-variant/40">
              {pins.map((pin, index) => (
                <div key={`${pin.id}-${index}`} className="flex items-center gap-2.5 px-3 py-2">
                  <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-sm border border-outline-variant/50 bg-surface-high text-on-surface-variant/80">
                    <Icon name="apps" size={15} />
                  </span>
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-title-sm text-on-surface">{pin.name}</p>
                    <p className="truncate font-mono text-[9px] text-outline" title={pin.target}>{pin.target || "No target"}</p>
                  </div>
                  <Badge tone="muted">{pin.kind || "shortcut"}</Badge>
                  <div className="flex items-center gap-0.5">
                    <IconButton icon="play_arrow" label={`Launch ${pin.name}`} size={14} disabled={busy !== ""} onClick={() => launchPin(pin)} />
                    <IconButton icon="arrow_upward" label={`Move ${pin.name} up`} size={14} onClick={() => move(index, -1)} disabled={index === 0} />
                    <IconButton icon="arrow_downward" label={`Move ${pin.name} down`} size={14} onClick={() => move(index, 1)} disabled={index === pins.length - 1} />
                    <IconButton icon="close" label={`Remove ${pin.name}`} size={14} disabled={busy !== ""} onClick={() => removePin(pin)} />
                  </div>
                </div>
              ))}
              {pins.length === 0 && (
                <div className="px-4 py-8 text-center">
                  <p className="text-title-sm text-on-surface">No pinned apps</p>
                  <p className="mt-1 text-body-sm text-outline">Pin an installed application below. An empty list is preserved across restarts.</p>
                </div>
              )}
            </div>
            <div className="flex items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <button
                type="button"
                onClick={() => execute("open_path", { path: shell.configPath }, { success: "Opened shell-host.json" })}
                className="focus-ring flex items-center gap-1.5 font-mono text-[9px] uppercase tracking-[0.08em] text-primary hover:underline"
              >
                <Icon name="edit_note" size={13} /> Open shell-host.json
              </button>
              <div className="flex items-center gap-2">
                <Button size="sm" icon="undo" disabled={!dirtyOrder} onClick={() => setPins(live?.pins ?? [])}>Discard</Button>
                <Button size="sm" variant="primary" icon="save" loading={busy === "save"} disabled={!dirtyOrder || busy !== ""} onClick={saveOrder}>Save order</Button>
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Pin an installed app"
              hint="Searches the same Windows Start catalog the Start menu indexes."
              icon="search"
              action={<Badge tone="neutral">{catalog ? `${catalog.total} matches` : "catalog"}</Badge>}
            />
            <div className="p-3">
              <div className="flex gap-2">
                <input
                  value={query}
                  onChange={(event) => setQuery(event.target.value)}
                  onKeyDown={(event) => {
                    if (event.key === "Enter") void searchCatalog();
                  }}
                  placeholder="Search installed applications…"
                  className="focus-ring h-8 min-w-0 flex-1 rounded border border-outline-variant/80 bg-surface-lowest/80 px-2.5 text-[12px] text-on-surface placeholder:text-outline"
                />
                <Button size="sm" icon="search" loading={busy === "catalog"} disabled={!hostReady || busy !== ""} onClick={searchCatalog}>Search</Button>
              </div>
              {catalog && (
                <div className="mt-3 divide-y divide-outline-variant/40 rounded-sm border border-outline-variant/50">
                  {catalog.apps.slice(0, 12).map((app) => {
                    const already = pins.some((pin) => pin.target.toLowerCase() === app.launchTarget.toLowerCase());
                    return (
                      <div key={app.id} className="flex items-center gap-2 px-2.5 py-1.5">
                        <div className="min-w-0 flex-1">
                          <p className="truncate text-[11.5px] text-on-surface">{app.displayName}</p>
                          <p className="truncate font-mono text-[8.5px] text-outline">{app.category ?? app.launchKind}</p>
                        </div>
                        {already ? (
                          <Badge tone="success" dot>pinned</Badge>
                        ) : (
                          <Button size="sm" icon="push_pin" disabled={busy !== ""} loading={busy === `pin:${app.id}`} onClick={() => pinCatalogApp(app)}>
                            Pin
                          </Button>
                        )}
                      </div>
                    );
                  })}
                  {catalog.apps.length === 0 && <p className="px-3 py-4 text-[11px] text-outline">No installed application matched “{catalog.total === 0 ? query : ""}”.</p>}
                </div>
              )}
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader
              title="Hosted Start"
              hint="The persistent ShellHost window, not the legacy PowerShell panel."
              icon="desktop_windows"
              action={<StatusDot tone={live?.visible ? "success" : hostReady ? "cyan" : "warning"} pulse={Boolean(live?.visible)} />}
            />
            <div className="space-y-2 p-3 text-[11px]">
              <div className="flex items-center justify-between gap-2">
                <span className="text-outline">Host</span>
                <span className={shell.running ? "text-success" : "text-warning"}>{shell.running ? `running · pid ${shell.pid ?? "?"}` : shell.available ? "stopped" : "missing"}</span>
              </div>
              <div className="flex items-center justify-between gap-2">
                <span className="text-outline">Start window</span>
                <span className={live?.visible ? "text-success" : "text-on-surface-variant"}>{live?.visible ? "visible" : live?.enabled === false ? "disabled" : "closed"}</span>
              </div>
              <div className="flex items-center justify-between gap-2">
                <span className="text-outline">Pins</span>
                <span className="font-mono text-on-surface-variant">{pins.length}</span>
              </div>
              <div className="flex items-center justify-between gap-2">
                <span className="text-outline">Layout</span>
                <span className="text-on-surface-variant">{layout}</span>
              </div>
              <div className="flex items-center justify-between gap-2">
                <span className="text-outline">Config</span>
                <span className="max-w-[170px] truncate font-mono text-[8.5px] text-on-surface-variant/70" title={shell.configPath}>{shell.configPath}</span>
              </div>
              <Divider className="my-1" />
              <div className="grid grid-cols-2 gap-2">
                <Button size="sm" icon="play_arrow" disabled={!hostReady || busy !== ""} onClick={openStart}>Open</Button>
                <Button size="sm" icon="close" variant="outline" disabled={!live?.visible || busy !== ""} onClick={closeStart}>Close</Button>
                <Button size="sm" icon="restart_alt" disabled={!shell.available || busy !== ""} onClick={() => execute("shell_restart", {}, { success: "ShellHost restarted", refresh: true })}>Restart</Button>
                <Button size="sm" icon="folder_open" onClick={() => execute("open_path", { path: shell.configPath }, { success: "Opened shell-host.json" })}>Config</Button>
              </div>
              <p className={cx("text-[10px] leading-4", hostReady ? "text-on-surface-variant/60" : "text-warning")}>{shell.detail}</p>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Windows Start" hint="Real Explorer preferences, applied immediately." icon="tune" />
            <div className="divide-y divide-outline-variant/40 px-3">
              <ToggleRow
                title="Show suggestions"
                description="Controls ContentDeliveryManager and Start tracking values. Explorer may need a restart."
                checked={suggestions}
                onChange={(value) => saveStartSettings(value)}
              />
              <ToggleRow
                title="Show recent items"
                description="Start_TrackDocs and Start_TrackProgs under Explorer\Advanced."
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

          <div className="rounded-md border border-outline-variant/50 bg-surface-low/40 p-3">
            <div className="flex items-start gap-2">
              <Icon name="info" size={14} className="mt-0.5 text-outline" />
              <p className="text-[10px] leading-4 text-on-surface-variant/60">
                The Start menu is a real WPF window owned by Teshii ShellHost. Closing Studio leaves it running with the same pins and layout; the legacy TeshiiStart.ps1 panel is only used when the host is not installed.
              </p>
            </div>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
