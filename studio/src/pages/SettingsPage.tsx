import { useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Divider } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, Meter, StatusDot } from "../components/ui/Feedback";
import { ToggleRow } from "../components/ui/Controls";
import { Modal } from "../components/ui/Modal";
import { Icon } from "../components/ui/Icon";
import { copyText } from "../lib/bridge";
import { formatBytes, formatDate, formatRelative, cx } from "../lib/utils";
import type { StudioAppearance } from "../lib/types";

const shortcuts = [
  { keys: "Ctrl K", label: "Open the command palette" },
  { keys: "Ctrl B", label: "Collapse or expand the sidebar" },
  { keys: "Ctrl Shift R", label: "Refresh local Studio state" },
  { keys: "Esc", label: "Close the active dialog or palette" },
];

const studioAppearances: { id: StudioAppearance; name: string; copy: string; colors: [string, string, string] }[] = [
  { id: "obsidian", name: "Obsidian", copy: "Cyan on deep obsidian", colors: ["#090F11", "#161D1E", "#22D3EE"] },
  { id: "cupertino-light", name: "Cupertino Light", copy: "macOS light surfaces", colors: ["#F5F5F7", "#FFFFFF", "#0071E3"] },
  { id: "cupertino-dark", name: "Cupertino Dark", copy: "macOS dark surfaces", colors: ["#1C1C1E", "#2C2C2E", "#0A84FF"] },
  { id: "liquid-glass", name: "Liquid Glass", copy: "Big Sur blue-violet", colors: ["#0A0F1A", "#172033", "#64D2FF"] },
  { id: "graphite", name: "Graphite", copy: "Monochrome studio", colors: ["#0E0E10", "#202024", "#F5F5F7"] },
];

export function SettingsPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const refresh = useStudio((state) => state.refresh);
  const toast = useStudio((state) => state.toast);
  const [resetOpen, setResetOpen] = useState(false);
  const [busy, setBusy] = useState<string | null>(null);

  const { status, settings } = data;
  const documentsRoot = status.root.replace(/[\\/][^\\/]+$/, "");
  const libraryPercent = status.storage.totalBytes ? Math.min(100, Math.round((status.storage.libraryBytes / status.storage.totalBytes) * 1000) / 10) : 0;

  const update = (key: "autoTheme" | "autoCursor" | "autoCrosshair" | "startAccent", value: boolean) => {
    execute("settings_update", { [key]: value }, { success: value ? "Setting enabled" : "Setting disabled" });
  };

  const chooseAppearance = async (appearance: StudioAppearance) => {
    document.documentElement.dataset.studioTheme = appearance;
    setBusy("appearance");
    await execute("settings_update", { appearance }, { success: "Studio appearance saved", refresh: true });
    setBusy(null);
  };

  const copy = async (value: string, label: string) => {
    const copied = await copyText(value);
    toast(copied ? `${label} copied` : "Clipboard unavailable", copied ? "success" : "error", copied ? value : undefined);
  };

  const reveal = (path: string, label: string) => {
    execute("open_path", { path }, { success: `Opened ${label}`, refresh: false });
  };

  const installSamples = async () => {
    setBusy("samples");
    await execute("samples_install", {}, { success: "Bundled sample scenes installed" });
    setBusy(null);
  };

  const resetSettings = async () => {
    setBusy("reset");
    await execute("settings_reset", {}, { success: "Studio settings restored to defaults" });
    setBusy(null);
    setResetOpen(false);
  };

  const diagnosticsReady = data.diagnostics.filter((item) => item.status === "ready").length;

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={data.status.admin ? "success" : "warning"} />
            {data.status.admin ? "Administrator session" : "Standard user"} · backend {data.status.backendVersion}
          </>
        }
        title="Settings & Diagnostics"
        description="Inspect the real machine state, tune automation, and open the files Studio writes. Changes apply immediately; failures are reported, never assumed."
        actions={
          <>
            <Button icon="refresh" onClick={() => refresh()}>Refresh state</Button>
            <Button icon="folder_open" onClick={() => reveal(status.root, "Studio folder")}>Open Studio folder</Button>
            <Button variant="primary" icon="fact_check" onClick={() => { window.location.hash = "#/setup"; }}>Run setup check</Button>
          </>
        }
      />

      <div className="mt-5 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
        <div className="min-w-0 space-y-4">
          <Panel>
            <PanelHeader
              title="Studio appearance"
              hint="Changes Teshii Studio only. Wallpaper, Windows theme, taskbar, and cursor settings are untouched."
              icon="palette"
              action={<Badge tone="cyan">Saved in settings.json</Badge>}
            />
            <div className="grid gap-2 p-3 sm:grid-cols-2 lg:grid-cols-3">
              {studioAppearances.map((appearance) => (
                <button
                  key={appearance.id}
                  type="button"
                  aria-pressed={settings.appearance === appearance.id}
                  disabled={busy === "appearance"}
                  onClick={() => chooseAppearance(appearance.id)}
                  className={cx(
                    "focus-ring rounded-md border p-2 text-left transition disabled:cursor-not-allowed disabled:opacity-60",
                    settings.appearance === appearance.id
                      ? "border-primary/60 bg-primary/[0.06] shadow-glow"
                      : "border-outline-variant/55 bg-surface-lowest/30 hover:border-primary/30",
                  )}
                >
                  <span
                    className="flex h-12 items-end gap-1 rounded-sm border border-black/20 p-1.5"
                    style={{ background: `linear-gradient(135deg, ${appearance.colors[0]} 0%, ${appearance.colors[1]} 100%)` }}
                  >
                    <span className="h-4 flex-1 rounded-[2px]" style={{ background: appearance.colors[1], opacity: 0.92 }} />
                    <span className="h-2.5 w-8 rounded-[2px]" style={{ background: appearance.colors[2] }} />
                  </span>
                  <span className="mt-2 flex items-center justify-between gap-1">
                    <span className="text-[11.5px] font-semibold text-on-surface">{appearance.name}</span>
                    {settings.appearance === appearance.id && <Icon name="check_circle" size={13} className="text-primary" filled />}
                  </span>
                  <span className="mt-0.5 block text-[9.5px] text-on-surface-variant/60">{appearance.copy}</span>
                </button>
              ))}
            </div>
            <div className="border-t border-outline-variant/40 px-4 py-2.5">
              <p className="text-[10px] leading-4 text-on-surface-variant/55">
                Appearance is a local UI preference persisted with the rest of Studio's settings. The desktop visual theme in Theme Studio remains a separate action.
              </p>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Automation" hint="Stored in settings.json and read by every Studio action." icon="auto_awesome" />
            <div className="divide-y divide-outline-variant/40 px-3">
              <ToggleRow
                title="Follow the wallpaper palette"
                description="Re-extract accent colors when a new wallpaper is applied. The extracted colors are written to Palette.inc."
                checked={settings.autoTheme}
                onChange={(value) => update("autoTheme", value)}
              />
              <ToggleRow
                title="Auto-tint the cursor"
                description="Regenerate the Wallpaper cursor pack from the active palette. Requires Build-Cursors.ps1 and System.Drawing."
                checked={settings.autoCursor}
                onChange={(value) => update("autoCursor", value)}
              />
              <ToggleRow
                title="Sync the crosshair color"
                description="Update crosshair.json when the theme changes. A running overlay restarts once."
                checked={settings.autoCrosshair}
                onChange={(value) => update("autoCrosshair", value)}
              />
              <ToggleRow
                title="Apply the Windows accent"
                description="Write AccentColor, ColorizationColor, and transparency values on theme apply."
                checked={settings.startAccent}
                onChange={(value) => update("startAccent", value)}
              />
            </div>
            <div className="flex items-center justify-between gap-2 border-t border-outline-variant/40 px-4 py-2.5">
              <p className="text-[10px] text-on-surface-variant/55">
                Current theme: <span className="text-primary">{settings.theme}</span> · cursor: <span className="text-on-surface">{settings.cursor || "Windows default"}</span>
              </p>
              <Button size="sm" variant="ghost" icon="settings_backup_restore" onClick={() => setResetOpen(true)}>
                Restore defaults
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Local paths"
              hint="Every path Studio reads or writes, verified on this machine."
              icon="folder"
              action={<Badge tone="muted">{formatBytes(status.storage.libraryBytes)} indexed</Badge>}
            />
            <div className="divide-y divide-outline-variant/30">
              {[
                { label: "Studio root", path: status.root, icon: "home" },
                { label: "Wallpaper library", path: `${status.root}\\Wallpapers`, icon: "wallpaper" },
                { label: "Cursor packs", path: `${status.root}\\Cursors`, icon: "arrow_selector_tool" },
                { label: "Profiles", path: `${status.root}\\Profiles`, icon: "layers" },
                { label: "Rainmeter skins", path: `${documentsRoot}\\Rainmeter\\Skins\\Mavuika`, icon: "widgets" },
              ].map((row) => (
                <div key={row.label} className="flex items-center gap-2.5 px-3 py-2.5">
                  <span className="flex h-6 w-6 shrink-0 items-center justify-center rounded-sm border border-outline-variant/50 bg-surface-high/60 text-on-surface-variant/70">
                    <Icon name={row.icon} size={13} />
                  </span>
                  <div className="min-w-0 flex-1">
                    <p className="text-[11px] font-medium text-on-surface">{row.label}</p>
                    <p className="truncate font-mono text-[9px] text-outline" title={row.path}>{row.path}</p>
                  </div>
                  <IconButton icon="content_copy" label={`Copy ${row.label} path`} size={13} onClick={() => copy(row.path, row.label)} />
                  <IconButton icon="folder_open" label={`Open ${row.label}`} size={13} onClick={() => reveal(row.path, row.label)} />
                </div>
              ))}
            </div>
            <div className="border-t border-outline-variant/40 p-3">
              <div className="flex items-center justify-between">
                <p className="font-mono text-[9px] uppercase tracking-[0.1em] text-outline">Studio library usage</p>
                <p className="font-mono text-[9px] text-on-surface-variant/70">{formatBytes(status.storage.libraryBytes)} of {formatBytes(status.storage.totalBytes)}</p>
              </div>
              <Meter value={libraryPercent} className="mt-1.5" label="Studio library storage usage" />
              <p className="mt-1.5 text-[10px] text-on-surface-variant/55">{formatBytes(status.storage.freeBytes)} free on the Studio drive.</p>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="System information" hint="Read directly from Windows and the local toolchain." icon="computer" />
            <div className="grid gap-x-6 gap-y-0 p-4 sm:grid-cols-2">
              {[
                ["Operating system", `${status.os} · ${status.build}`],
                ["Architecture", status.arch],
                ["Resolution", `${status.resolution} @ ${status.dpi}%`],
                ["GPU", status.gpu],
                ["PowerShell", status.powershell],
                ["WebView2", status.webview2 ?? "Not detected"],
                [".NET desktop", status.dotnet ?? "Not detected"],
                ["Backend", `Teshii.Api ${status.backendVersion}`],
              ].map(([label, value]) => (
                <div key={label} className="flex items-center justify-between gap-3 border-b border-outline-variant/30 py-2 text-[11px] last:border-0 sm:[&:nth-last-child(2)]:border-0">
                  <span className="text-outline">{label}</span>
                  <span className="max-w-[220px] truncate text-right text-on-surface-variant" title={value}>{value}</span>
                </div>
              ))}
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Diagnostics"
              hint={`${diagnosticsReady} of ${data.diagnostics.length} checks ready.`}
              icon="fact_check"
              action={<Button size="sm" variant="outline" iconRight="arrow_forward" onClick={() => { window.location.hash = "#/setup"; }}>Setup details</Button>}
            />
            <div className="divide-y divide-outline-variant/30">
              {data.diagnostics.map((diagnostic) => (
                <div key={diagnostic.id} className="flex items-start gap-2.5 px-3 py-2.5">
                  <span
                    className={cx(
                      "mt-1.5 h-1.5 w-1.5 shrink-0 rounded-full",
                      diagnostic.status === "ready" ? "bg-success" : diagnostic.status === "warning" ? "bg-warning" : "bg-[#FF6B6B]",
                    )}
                  />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-2">
                      <p className="text-[11px] text-on-surface">{diagnostic.label}</p>
                      {diagnostic.version && <Badge tone="muted">{diagnostic.version}</Badge>}
                    </div>
                    <p className="truncate text-[10px] text-on-surface-variant/55">{diagnostic.detail}</p>
                  </div>
                  <Badge tone={diagnostic.status === "ready" ? "success" : diagnostic.status === "warning" ? "warning" : "danger"}>
                    {diagnostic.status}
                  </Badge>
                </div>
              ))}
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Recovery & logs" hint="Open the files used to audit and recover state." icon="description" />
            <div className="grid gap-2 p-3 sm:grid-cols-2">
              {[
                { label: "settings.json", path: `${status.root}\\settings.json`, icon: "settings" },
                { label: "settings backup", path: `${status.root}\\settings.json.bak`, icon: "history" },
                { label: "last applied", path: `${status.root}\\last-applied.json`, icon: "wallpaper" },
                { label: "jobs.log", path: `${status.root}\\jobs.log`, icon: "downloading" },
                { label: "crosshair.log", path: `${status.root}\\crosshair.log`, icon: "gps_fixed" },
                { label: "studio folder", path: status.root, icon: "folder" },
              ].map((row) => (
                <button
                  key={row.label}
                  type="button"
                  onClick={() => reveal(row.path, row.label)}
                  className="focus-ring flex items-center gap-2.5 rounded-sm border border-outline-variant/50 bg-surface-lowest/40 px-2.5 py-2 text-left transition hover:border-primary/30 hover:bg-surface-high/40"
                >
                  <Icon name={row.icon} size={14} className="text-primary/75" />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-[11px] text-on-surface">{row.label}</span>
                    <span className="block truncate font-mono text-[8.5px] text-outline">{row.path.replace(status.root, "…")}</span>
                  </span>
                  <Icon name="open_in_new" size={12} className="text-outline" />
                </button>
              ))}
            </div>
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <p className="text-[10px] text-on-surface-variant/55">Sample scenes are re-copied only when missing.</p>
              <Button size="sm" icon="wallpaper" loading={busy === "samples"} onClick={installSamples}>
                Reinstall sample scenes
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Keyboard" hint="Bindings implemented by the Studio shell." icon="keyboard" />
            <div className="grid gap-2 p-3 sm:grid-cols-2">
              {shortcuts.map((row) => (
                <div key={row.keys} className="flex items-center justify-between gap-3 rounded-sm border border-outline-variant/40 bg-surface-lowest/30 px-2.5 py-2">
                  <span className="text-[10.5px] text-on-surface-variant/75">{row.label}</span>
                  <span className="shrink-0 rounded-sm border border-outline-variant/70 bg-surface-high px-1.5 py-0.5 font-mono text-[9px] text-on-surface-variant">{row.keys}</span>
                </div>
              ))}
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader title="Integrations" hint="Detected executables and shell hooks." icon="extension" />
            <div className="space-y-2 p-3">
              {[
                { name: "Rainmeter", state: status.rainmeter, icon: "monitor_heart" },
                { name: "Lively Wallpaper", state: status.lively, icon: "wallpaper" },
                { name: "TranslucentTB", state: status.translucentTb, icon: "view_agenda" },
              ].map((tool) => (
                <div key={tool.name} className="rounded-sm border border-outline-variant/50 bg-surface-lowest/30 p-2.5">
                  <div className="flex items-center gap-2">
                    <span className="flex h-6 w-6 items-center justify-center rounded-sm border border-outline-variant/40 bg-surface-high text-primary/80">
                      <Icon name={tool.icon} size={13} />
                    </span>
                    <div className="min-w-0 flex-1">
                      <p className="truncate text-[11px] text-on-surface">{tool.name}</p>
                      <p className="truncate font-mono text-[8.5px] text-outline">
                        {tool.state.installed ? (tool.state.running ? "Running" : "Installed · idle") : "Not detected"}
                      </p>
                    </div>
                    <StatusDot tone={tool.state.installed ? (tool.state.running ? "success" : "warning") : "danger"} pulse={tool.state.running} />
                  </div>
                  {tool.state.path && (
                    <button
                      type="button"
                      onClick={() => execute("open_target", { target: tool.state.path! }, { success: `Opening ${tool.name}`, refresh: false })}
                      className="focus-ring mt-1.5 flex w-full items-center gap-1 truncate font-mono text-[8.5px] text-primary/80 hover:underline"
                    >
                      <Icon name="play_arrow" size={10} /> {tool.state.path}
                    </button>
                  )}
                </div>
              ))}
              <div className="flex items-center justify-between rounded-sm border border-outline-variant/50 px-2.5 py-1.5">
                <span className="text-[10.5px] text-on-surface-variant/70">FFmpeg</span>
                <Badge tone={status.ffmpeg.available ? "success" : "danger"} dot>{status.ffmpeg.available ? "Ready" : "Missing"}</Badge>
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="State snapshot" hint="A concise view of persisted Studio state." icon="data_object" />
            <div className="space-y-2 p-3 text-[11px]">
              {[
                ["Active theme", settings.theme],
                ["Cursor", settings.cursor ? `${settings.cursor} · ${settings.cursorShape}` : "Windows default"],
                ["Wallpapers", `${data.wallpapers.length} indexed`],
                ["Cursor packs", `${status.cursorPacks} on disk`],
                ["Profiles", `${data.profiles.length} saved`],
                ["Last applied", status.lastApplied ? formatRelative(status.lastApplied.appliedAt) : "Never"],
              ].map(([label, value]) => (
                <div key={label} className="flex items-center justify-between gap-2 border-b border-outline-variant/30 pb-1.5 last:border-0">
                  <span className="text-outline">{label}</span>
                  <span className="max-w-[170px] truncate text-right text-on-surface-variant">{value}</span>
                </div>
              ))}
              {status.lastApplied && (
                <>
                  <Divider className="my-1" />
                  <p className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">Last wallpaper</p>
                  <p className="truncate text-[11px] text-on-surface">{status.lastApplied.title}</p>
                  <p className="font-mono text-[8.5px] text-outline">{formatDate(status.lastApplied.appliedAt)}</p>
                </>
              )}
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="About Teshii Studio" icon="info" />
            <div className="p-3">
              <div className="flex items-center gap-2.5">
                <span className="flex h-9 w-9 items-center justify-center rounded-md border border-primary/25 bg-primary/10 text-primary">
                  <Icon name="storm" size={19} filled />
                </span>
                <div>
                  <p className="font-display text-title-md text-on-surface">Teshii Studio</p>
                  <p className="font-mono text-[9px] text-outline">v{status.backendVersion} · local desktop suite</p>
                </div>
              </div>
              <p className="mt-2.5 text-[10.5px] leading-4 text-on-surface-variant/60">
                Obsidian Fluent interface built with Tauri, React, and Tailwind. The PowerShell engine remains the source of truth for Windows
                customization.
              </p>
              <div className="mt-3 grid grid-cols-2 gap-2">
                <Button size="sm" icon="folder_open" onClick={() => reveal(status.root, "Studio folder")}>Data</Button>
                <Button size="sm" icon="open_in_new" onClick={() => execute("open_uri", { uri: "https://github.com/Masrofii/Bg_theme" }, { refresh: false })}>Repository</Button>
              </div>
            </div>
          </Panel>
        </aside>
      </div>

      <Modal
        open={resetOpen}
        onClose={() => setResetOpen(false)}
        title="Restore Studio settings?"
        description="Palette automation, cursor selection, and Start accent behavior return to their defaults."
        icon="settings_backup_restore"
        size="sm"
        footer={
          <>
            <Button onClick={() => setResetOpen(false)}>Keep current</Button>
            <Button variant="danger" icon="restart_alt" loading={busy === "reset"} onClick={resetSettings}>
              Restore defaults
            </Button>
          </>
        }
      >
        <p className="text-body-sm leading-5 text-on-surface-variant/75">
          This writes a fresh <span className="font-mono text-[11px]">settings.json</span>. Wallpapers, cursor packs, profiles, and Rainmeter skins are
          not deleted. The active Windows cursor and accent are not changed until the next theme or cursor apply.
        </p>
      </Modal>
    </PageContainer>
  );
}
