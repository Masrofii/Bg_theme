import { useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Divider } from "../components/ui/Surface";
import { Button } from "../components/ui/Button";
import { Badge, Meter, StatusDot } from "../components/ui/Feedback";
import { Icon } from "../components/ui/Icon";
import { cx } from "../lib/utils";
import type { Diagnostic } from "../lib/types";

interface Prerequisite {
  id: string;
  label: string;
  detail: string;
  icon: string;
  group: "System" | "Media" | "Shell" | "Studio";
  optional?: boolean;
  help?: { label: string; uri: string };
}

const prerequisites: Prerequisite[] = [
  { id: "windows", label: "Windows 11", detail: "Required for shell accent APIs, taskbar hooks, and WebView2.", icon: "desktop_windows", group: "System" },
  { id: "webview2", label: "WebView2 Runtime", detail: "Renders the Studio interface inside the desktop shell.", icon: "public", group: "System", help: { label: "Runtime download", uri: "https://developer.microsoft.com/microsoft-edge/webview2/" } },
  { id: "powershell", label: "PowerShell 5.1+", detail: "Runs the local customization engine.", icon: "terminal", group: "System" },
  { id: "dotnet", label: ".NET Desktop Runtime", detail: "Needed by the original WPF Studio fallback.", icon: "code", group: "System", optional: true, help: { label: "Download .NET", uri: "https://dotnet.microsoft.com/download/dotnet/8.0" } },
  { id: "ffmpeg", label: "FFmpeg", detail: "Encodes seamless video loops and generates thumbnails.", icon: "movie", group: "Media", help: { label: "FFmpeg builds", uri: "https://www.gyan.dev/ffmpeg/builds/" } },
  { id: "ytdlp", label: "yt-dlp", detail: "Fetches catalog clips before they are looped and applied.", icon: "download", group: "Media", optional: true, help: { label: "yt-dlp releases", uri: "https://github.com/yt-dlp/yt-dlp/releases" } },
  { id: "lively", label: "Lively Wallpaper", detail: "Plays video wallpapers and verifies that a scene was applied.", icon: "wallpaper", group: "Media", help: { label: "Lively site", uri: "https://www.rocksdanister.com/lively/" } },
  { id: "rainmeter", label: "Rainmeter", detail: "Hosts the Mavuika clock, system, player, and visualizer widgets.", icon: "widgets", group: "Shell", help: { label: "Rainmeter download", uri: "https://www.rainmeter.net/" } },
  { id: "translucenttb", label: "TranslucentTB", detail: "Optional taskbar surface control. Acrylic, blur, clear, and opaque styles.", icon: "view_agenda", group: "Shell", optional: true, help: { label: "Microsoft Store", uri: "ms-windows-store://pdp/?productid=9N4T4H0K4N4K" } },
  { id: "scripts", label: "Studio scripts", detail: "The engine, storage helpers, cursor builders, and overlay script.", icon: "description", group: "Studio" },
  { id: "storage", label: "Writable Studio folder", detail: "Documents\\Teshii must be writable for state and generated files.", icon: "folder", group: "Studio" },
  { id: "samples", label: "Bundled scenes", detail: "Six sample wallpapers install into Wallpapers\\Samples on first run.", icon: "photo_library", group: "Studio" },
];

const groupCopy: Record<Prerequisite["group"], string> = {
  System: "Windows and the runtime that hosts the Studio interface.",
  Media: "Video loops, catalog tools, and the Lively verification path.",
  Shell: "Desktop customization hooks outside the Studio window.",
  Studio: "Local engine files, storage permissions, and starter assets.",
};

export function SetupWizardPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const refresh = useStudio((state) => state.refresh);
  const toast = useStudio((state) => state.toast);
  const navigate = useNavigate();
  const [running, setRunning] = useState(false);

  const byId = useMemo(() => new Map(data.diagnostics.map((item) => [item.id, item])), [data.diagnostics]);

  const stateFor = (item: Prerequisite): Diagnostic => {
    const match = byId.get(item.id);
    if (match) return match;
    const guess: Diagnostic["status"] = item.optional ? "warning" : "missing";
    return { id: item.id, label: item.label, detail: "No diagnostic reported by the local engine.", status: guess, version: null };
  };

  const states = prerequisites.map((item) => ({ item, state: stateFor(item) }));
  const required = states.filter((entry) => !entry.item.optional);
  const ready = states.filter((entry) => entry.state.status === "ready").length;
  const requiredReady = required.filter((entry) => entry.state.status === "ready").length;
  const blocked = required.filter((entry) => entry.state.status !== "ready");
  const percent = Math.round((ready / prerequisites.length) * 100);
  const groups: Prerequisite["group"][] = ["System", "Media", "Shell", "Studio"];

  const scan = async () => {
    setRunning(true);
    await refresh();
    await new Promise((resolve) => window.setTimeout(resolve, 350));
    setRunning(false);
    toast("Diagnostics rescanned", "success");
  };

  const openHelp = (entry: Prerequisite) => {
    if (!entry.help) {
      toast("No install link for this component", "info");
      return;
    }
    if (entry.help.uri.startsWith("ms-")) {
      execute("open_uri", { uri: entry.help.uri }, { refresh: false });
    } else {
      execute("open_uri", { uri: entry.help.uri }, { refresh: false });
    }
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={blocked.length ? "warning" : "success"} pulse={running} />
            {blocked.length ? `${blocked.length} required check${blocked.length === 1 ? "" : "s"} ${blocked.length === 1 ? "needs" : "need"} attention` : "All required checks are ready"}
          </>
        }
        title="Setup & Readiness"
        description="Verify the runtime, tools, and local engine that Studio depends on. Checks read real versions and paths; install actions open official sources."
        actions={
          <>
            <Button icon="folder_open" onClick={() => execute("open_path", { path: data.status.root }, { refresh: false })}>Open folder</Button>
            <Button icon="description" onClick={() => navigate("/settings")}>Diagnostics</Button>
            <Button variant="primary" icon="refresh" loading={running} onClick={scan}>Rescan</Button>
          </>
        }
      />

      <div className="mt-5 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
        <div className="min-w-0 space-y-4">
          <Panel className="overflow-hidden">
            <div className="relative flex flex-wrap items-center justify-between gap-4 p-5">
              <div
                className="pointer-events-none absolute inset-0 opacity-70"
                style={{ background: "radial-gradient(90% 120% at 8% 0%, rgba(34,211,238,0.10) 0%, transparent 55%)" }}
              />
              <div className="relative">
                <p className="label-caps mb-1 text-[9px]">Readiness</p>
                <h2 className="font-display text-headline-lg text-on-surface">
                  {ready} of {prerequisites.length} components ready
                </h2>
                <p className="mt-1 max-w-lg text-[11.5px] leading-5 text-on-surface-variant/65">
                  {blocked.length === 0
                    ? "Core dependencies are satisfied. Optional components only affect specific studios."
                    : `Required: ${blocked.map((entry) => entry.item.label).join(", ")}. Studio remains usable with degraded features until these are resolved.`}
                </p>
              </div>
              <div className="relative w-full max-w-[230px]">
                <div className="flex items-end justify-between">
                  <span className="font-mono text-[9px] uppercase tracking-[0.1em] text-outline">Completion</span>
                  <span className="font-mono text-[20px] leading-none text-primary">{percent}%</span>
                </div>
                <Meter value={percent} className="mt-2" label="Setup completion" />
                <div className="mt-2 flex items-center justify-between font-mono text-[9px] text-outline">
                  <span>{requiredReady}/{required.length} required</span>
                  <span>{ready - requiredReady} optional</span>
                </div>
              </div>
            </div>
          </Panel>

          {groups.map((group) => {
            const entries = states.filter((entry) => entry.item.group === group);
            const readyCount = entries.filter((entry) => entry.state.status === "ready").length;
            return (
              <Panel key={group}>
                <PanelHeader
                  title={group}
                  hint={groupCopy[group]}
                  icon={group === "System" ? "desktop_windows" : group === "Media" ? "movie" : group === "Shell" ? "layers" : "folder"}
                  action={<Badge tone={readyCount === entries.length ? "success" : "muted"} dot={readyCount === entries.length}>{readyCount}/{entries.length}</Badge>}
                />
                <div className="divide-y divide-outline-variant/30">
                  {entries.map(({ item, state }) => {
                    const ok = state.status === "ready";
                    const warn = state.status === "warning";
                    return (
                      <div key={item.id} className="flex flex-wrap items-center gap-3 px-3.5 py-3">
                        <span
                          className={cx(
                            "flex h-8 w-8 shrink-0 items-center justify-center rounded-sm border",
                            ok
                              ? "border-success/25 bg-success/[0.07] text-success"
                              : warn
                                ? "border-warning/30 bg-warning/[0.07] text-warning"
                                : "border-outline-variant/60 bg-surface-high/60 text-outline",
                          )}
                        >
                          <Icon name={ok ? "check" : item.icon} size={16} />
                        </span>
                        <div className="min-w-0 flex-1">
                          <div className="flex flex-wrap items-center gap-2">
                            <p className="text-title-sm text-on-surface">{item.label}</p>
                            {item.optional && <Badge tone="muted">Optional</Badge>}
                            {state.version && <Badge tone={ok ? "muted" : "warning"}>{state.version}</Badge>}
                          </div>
                          <p className="mt-0.5 text-[10.5px] leading-4 text-on-surface-variant/60">{state.detail || item.detail}</p>
                          {state.detail && state.detail !== item.detail && !ok && (
                            <p className="mt-0.5 text-[10px] leading-4 text-warning/85">{item.detail}</p>
                          )}
                        </div>
                        <div className="flex shrink-0 items-center gap-1.5">
                          <Badge tone={ok ? "success" : warn ? "warning" : "danger"}>{ok ? "Ready" : warn ? "Attention" : "Missing"}</Badge>
                          {!ok && item.help && (
                            <Button size="sm" variant="outline" icon="open_in_new" onClick={() => openHelp(item)}>
                              Install
                            </Button>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              </Panel>
            );
          })}

          <Panel>
            <PanelHeader title="Next steps" hint="Everything below is available from the sidebar once required checks pass." icon="rocket_launch" />
            <div className="grid gap-2 p-3 sm:grid-cols-2">
              {[
                { to: "/wallpapers", icon: "wallpaper", title: "Apply a scene", copy: "Choose a bundled sample or build a video loop." },
                { to: "/theme", icon: "palette", title: "Tune the palette", copy: "Extract colors from the active wallpaper and sync widgets." },
                { to: "/widgets", icon: "widgets", title: "Place widgets", copy: "Enable Rainmeter skins and drag their screen positions." },
                { to: "/profiles", icon: "layers", title: "Capture a profile", copy: "Save the entire composition for one-click restore." },
              ].map((step) => (
                <button
                  key={step.to}
                  type="button"
                  onClick={() => navigate(step.to)}
                  className="focus-ring flex items-start gap-2.5 rounded-sm border border-outline-variant/50 bg-surface-lowest/40 p-2.5 text-left transition hover:border-primary/30 hover:bg-surface-high/30"
                >
                  <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-sm border border-outline-variant/40 bg-surface-high text-primary/80">
                    <Icon name={step.icon} size={14} />
                  </span>
                  <span className="min-w-0">
                    <span className="block text-[11.5px] font-semibold text-on-surface">{step.title}</span>
                    <span className="block text-[10px] leading-4 text-on-surface-variant/55">{step.copy}</span>
                  </span>
                </button>
              ))}
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader title="Environment" hint="Read from the current Windows session." icon="sensors" />
            <div className="space-y-2 p-3 text-[11px]">
              {[
                ["OS", `${data.status.os} ${data.status.build}`],
                ["Architecture", data.status.arch],
                ["PowerShell", data.status.powershell],
                ["WebView2", data.status.webview2 ?? "Not detected"],
                ["Admin", data.status.admin ? "Yes" : "No"],
                ["DPI", `${data.status.dpi}%`],
                ["Display", data.status.resolution],
              ].map(([label, value]) => (
                <div key={label} className="flex items-center justify-between gap-2 border-b border-outline-variant/30 pb-1.5 last:border-0">
                  <span className="text-outline">{label}</span>
                  <span className="max-w-[180px] truncate text-right text-on-surface-variant">{value}</span>
                </div>
              ))}
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Required checks" hint="Unblock core Studio features." icon="fact_check" />
            <div className="p-3">
              {blocked.length === 0 ? (
                <div className="flex flex-col items-center py-4 text-center">
                  <span className="flex h-10 w-10 items-center justify-center rounded-full border border-success/25 bg-success/[0.08] text-success">
                    <Icon name="check_circle" size={20} filled />
                  </span>
                  <p className="mt-2 text-title-sm text-on-surface">All required checks pass</p>
                  <p className="mt-0.5 text-[10.5px] text-on-surface-variant/60">Optional tools only add extra studios.</p>
                </div>
              ) : (
                <div className="space-y-2">
                  {blocked.map(({ item, state }) => (
                    <div key={item.id} className="rounded-sm border border-warning/25 bg-warning/[0.04] p-2.5">
                      <div className="flex items-center gap-2">
                        <Icon name={item.icon} size={13} className="text-warning" />
                        <p className="flex-1 text-[11px] text-on-surface">{item.label}</p>
                        <Badge tone="warning">{state.status}</Badge>
                      </div>
                      <p className="mt-1 text-[10px] leading-4 text-on-surface-variant/60">{item.detail}</p>
                      {item.help && (
                        <Button size="sm" variant="outline" className="mt-1.5 w-full" icon="open_in_new" onClick={() => openHelp(item)}>
                          {item.help.label}
                        </Button>
                      )}
                    </div>
                  ))}
                </div>
              )}
            </div>
            <div className="border-t border-outline-variant/40 p-3">
              <Button size="sm" variant="primary" className="w-full" icon="refresh" loading={running} onClick={scan}>
                Rescan dependencies
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Engine" hint="The PowerShell layer that performs every change." icon="terminal" />
            <div className="space-y-2 p-3 text-[11px]">
              <div className="flex items-center justify-between">
                <span className="text-outline">Backend</span>
                <span className="font-mono text-on-surface-variant">v{data.status.backendVersion}</span>
              </div>
              <div className="flex items-center justify-between">
                <span className="text-outline">Profiles</span>
                <span className="font-mono text-on-surface-variant">{data.profiles.length}</span>
              </div>
              <div className="flex items-center justify-between">
                <span className="text-outline">Storage helpers</span>
                <Badge tone={data.diagnostics.find((item) => item.id === "scripts")?.status === "ready" ? "success" : "warning"} dot>
                  {data.diagnostics.find((item) => item.id === "scripts")?.status === "ready" ? "Loaded" : "Check"}
                </Badge>
              </div>
              <Divider className="my-1" />
              <p className="text-[10px] leading-4 text-on-surface-variant/55">
                Studio does not install components silently. Buttons open official sources; rescan verifies the result.
              </p>
            </div>
          </Panel>

          <div className="flex items-start gap-2 rounded-md border border-outline-variant/50 bg-surface-low/40 p-3">
            <Icon name="security" size={14} className="mt-0.5 text-outline" />
            <p className="text-[10px] leading-4 text-on-surface-variant/60">
              No remote telemetry. Diagnostics are computed locally from registry keys, file paths, process state, and version metadata.
            </p>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
