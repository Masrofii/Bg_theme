import { useEffect, useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, EmptyState, Field } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, Meter, StatusDot, Kbd } from "../components/ui/Feedback";
import { Slider, Tabs } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { fileUrl, isTauri, pickFile } from "../lib/bridge";
import { formatBytes, formatDuration, cx } from "../lib/utils";
import type { DownloadItem } from "../lib/types";

type Tab = "queue" | "catalog" | "finished";

function statusLabel(item: DownloadItem): string {
  if (item.status === "downloading") return item.phase || "Building";
  if (item.status === "ready") return "Ready";
  if (item.status === "partial") return "Partial";
  if (item.status === "failed") return "Failed";
  return "Not downloaded";
}

function statusTone(item: DownloadItem): "cyan" | "success" | "warning" | "danger" | "muted" {
  if (item.status === "downloading") return "cyan";
  if (item.status === "ready") return "success";
  if (item.status === "partial") return "warning";
  if (item.status === "failed") return "danger";
  return "muted";
}

export function DownloadsPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const refresh = useStudio((state) => state.refresh);
  const toast = useStudio((state) => state.toast);
  const navigate = useNavigate();
  const [tab, setTab] = useState<Tab>("queue");
  const [maxSeconds, setMaxSeconds] = useState(0);
  const [busy, setBusy] = useState<string | null>(null);

  const downloads = data.downloads;
  const active = downloads.filter((item) => item.status === "downloading");
  const finished = downloads.filter((item) => item.status === "ready" || item.status === "partial" || item.status === "failed");
  const catalog = downloads.filter((item) => item.status === "not_downloaded");
  const builderReady = Boolean(data.status.ffmpeg.available);
  const current = tab === "catalog" ? catalog : tab === "finished" ? finished : active;

  useEffect(() => {
    if (active.length === 0) return;
    const timer = window.setInterval(() => {
      refresh();
    }, 4000);
    return () => window.clearInterval(timer);
  }, [active.length, refresh]);

  const build = async (item: DownloadItem) => {
    if (!builderReady) {
      toast("FFmpeg is not available", "error", "Install FFmpeg or run Setup to restore the bundled toolchain.");
      return;
    }
    setBusy(item.id);
    const result = await execute("downloads_build", { id: item.id, title: item.title, maxSeconds }, { success: `Build started: ${item.title}`, refresh: false });
    setBusy(null);
    if (result) {
      setTab("queue");
      refresh();
    }
  };

  const buildLocal = async () => {
    if (!isTauri) {
      toast("Local video import needs the desktop app", "info", "The browser dev shell cannot read absolute Windows paths.");
      return;
    }
    const path = await pickFile("video");
    if (!path) return;
    setBusy("local");
    const result = await execute("downloads_build_local", { path, maxSeconds }, { success: "Local video build started", refresh: false });
    setBusy(null);
    if (result) {
      setTab("queue");
      refresh();
    }
  };

  const cancel = async (item: DownloadItem) => {
    setBusy(`cancel-${item.id}`);
    await execute("downloads_cancel", { id: item.id }, { success: `Cancellation requested: ${item.title}` });
    setBusy(null);
  };

  const reveal = (item: DownloadItem) => {
    execute("open_path", { path: item.outputPath ?? `${data.status.root}\\Wallpapers\\${item.id}` }, { refresh: false });
  };

  const summary = useMemo(
    () => ({
      active: active.length,
      ready: finished.filter((item) => item.status === "ready").length,
      catalog: catalog.length,
      totalBytes: data.status.storage.libraryBytes,
    }),
    [active.length, finished, catalog.length, data.status.storage.libraryBytes],
  );

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={active.length ? "cyan" : "muted"} pulse={active.length > 0} />
            {active.length ? `${active.length} build${active.length === 1 ? "" : "s"} running` : "Builder idle"} · {summary.catalog} catalog entries
          </>
        }
        title="Downloads & Builds"
        description="Turn a YouTube catalog entry or a local video into a seamless Lively loop. Progress is read from the builder's own progress.json, not simulated."
        actions={
          <>
            <IconButton icon="refresh" label="Refresh build state" onClick={() => refresh()} />
            <Button icon="movie" onClick={buildLocal} loading={busy === "local"}>
              Build from file
            </Button>
            <Button variant="primary" icon="explore" onClick={() => setTab("catalog")}>
              Browse catalog
            </Button>
          </>
        }
      />

      {!builderReady && (
        <div className="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-md border border-warning/30 bg-warning/[0.06] px-3.5 py-2.5">
          <div className="flex items-start gap-2.5">
            <Icon name="warning" size={17} className="mt-0.5 text-warning" />
            <div>
              <p className="text-title-sm text-tertiary">FFmpeg was not detected</p>
              <p className="mt-0.5 text-[11px] text-on-surface-variant/70">Builds stay disabled until FFmpeg is available. Existing loops remain playable and applicable.</p>
            </div>
          </div>
          <Button size="sm" icon="fact_check" onClick={() => navigate("/setup")}>
            Open Setup
          </Button>
        </div>
      )}

      <div className="mt-4 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
        <div className="min-w-0 space-y-4">
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            {[
              { label: "Running", value: String(summary.active), icon: "downloading", tone: summary.active ? "text-primary" : "text-outline" },
              { label: "Ready loops", value: String(summary.ready), icon: "check_circle", tone: "text-success" },
              { label: "Catalog", value: String(summary.catalog), icon: "explore", tone: "text-on-surface-variant" },
              { label: "Library", value: formatBytes(summary.totalBytes), icon: "storage", tone: "text-on-surface-variant" },
            ].map((stat) => (
              <div key={stat.label} className="flex items-center gap-2.5 rounded-md border border-outline-variant/60 bg-surface-low/70 px-3 py-2.5">
                <Icon name={stat.icon} size={16} className={stat.tone} />
                <div>
                  <p className="font-mono text-[8.5px] uppercase tracking-[0.12em] text-outline">{stat.label}</p>
                  <p className="truncate text-title-sm text-on-surface">{stat.value}</p>
                </div>
              </div>
            ))}
          </div>

          <Panel>
            <PanelHeader
              title="Build queue"
              hint="The builder writes phase and percent into each wallpaper folder."
              icon="downloading"
              action={<Badge tone={active.length ? "cyan" : "muted"} dot={active.length > 0}>{active.length ? "Running" : "Empty"}</Badge>}
            />
            <div className="flex flex-wrap items-center justify-between gap-2 border-b border-outline-variant/40 px-3 py-2">
              <Tabs
                ariaLabel="Download view"
                value={tab}
                onChange={setTab}
                size="sm"
                options={[
                  { value: "queue", label: "Active", count: active.length },
                  { value: "catalog", label: "Catalog", count: catalog.length },
                  { value: "finished", label: "Finished", count: finished.length },
                ]}
              />
              <span className="font-mono text-[9px] text-outline">{current.length} entries</span>
            </div>

            {current.length === 0 ? (
              <EmptyState
                icon={tab === "queue" ? "check_circle" : tab === "catalog" ? "explore" : "movie"}
                title={tab === "queue" ? "No builds are running" : tab === "catalog" ? "Catalog is empty" : "No finished builds yet"}
                description={
                  tab === "queue"
                    ? "Start a build from the catalog or import a local video. Active encodes appear here with real FFmpeg progress."
                    : tab === "catalog"
                      ? "The Mavuika catalog was not found. Import a local video to build a loop without a catalog."
                      : "Completed and failed builds are listed after the builder writes its progress file."
                }
                action={
                  tab === "queue" ? (
                    <Button variant="primary" icon="movie" onClick={buildLocal}>Build from a local video</Button>
                  ) : undefined
                }
              />
            ) : (
              <div className="divide-y divide-outline-variant/40">
                {current.map((item) => {
                  const running = item.status === "downloading";
                  return (
                    <div key={item.id} className="flex flex-col gap-2 px-3 py-3 sm:flex-row sm:items-center">
                      <div className="relative h-[54px] w-[92px] shrink-0 overflow-hidden rounded-sm border border-outline-variant/60 bg-surface-high">
                        {item.thumb ? (
                          <img src={fileUrl(item.thumb)} alt="" className="h-full w-full object-cover" />
                        ) : (
                          <div className="flex h-full w-full items-center justify-center bg-[radial-gradient(circle_at_40%_30%,#14303A_0%,#090F11_75%)] text-primary/50">
                            <Icon name={running ? "downloading" : "movie"} size={22} />
                          </div>
                        )}
                        {running && <div className="absolute inset-x-0 bottom-0 h-0.5 bg-white/10"><div className="h-full bg-primary transition-all" style={{ width: `${item.progress}%` }} /></div>}
                      </div>
                      <div className="min-w-0 flex-1">
                        <div className="flex flex-wrap items-center gap-2">
                          <p className="truncate text-title-sm text-on-surface">{item.title}</p>
                          <Badge tone={statusTone(item)} dot={running}>{statusLabel(item)}</Badge>
                          {item.track && <Badge tone="muted">{item.track}</Badge>}
                        </div>
                        <p className="mt-0.5 truncate font-mono text-[9px] uppercase tracking-[0.05em] text-outline">
                          {item.id} · {item.duration ? formatDuration(item.duration) : "duration unknown"} · {item.bytes ? formatBytes(item.bytes) : "no output yet"}
                        </p>
                        {running ? (
                          <div className="mt-1.5 flex items-center gap-2">
                            <Meter value={item.progress} label={`${item.title} build progress`} className="max-w-[280px]" />
                            <span className="font-mono text-[9px] text-primary">{Math.round(item.progress)}%</span>
                          </div>
                        ) : (
                          <p className="mt-0.5 line-clamp-1 text-[10px] text-on-surface-variant/55">{item.detail}</p>
                        )}
                      </div>
                      <div className="flex shrink-0 items-center gap-1">
                        {running ? (
                          <Button size="sm" icon="cancel" loading={busy === `cancel-${item.id}`} disabled={!item.canCancel} onClick={() => cancel(item)}>
                            Cancel
                          </Button>
                        ) : (
                          <>
                            {item.outputPath && <IconButton icon="folder_open" label={`Reveal ${item.title}`} size={15} onClick={() => reveal(item)} />}
                            {(item.status === "ready" || item.status === "partial") && (
                              <Button size="sm" icon="desktop_windows" onClick={() => execute("wallpaper_apply", { id: item.id }, { success: "Wallpaper applied" })}>
                                Apply
                              </Button>
                            )}
                            {item.canBuild && (
                              <Button size="sm" variant="primary" icon="play_arrow" loading={busy === item.id} disabled={!builderReady} onClick={() => build(item)}>
                                {item.status === "failed" ? "Retry" : "Build"}
                              </Button>
                            )}
                          </>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </Panel>

          <Panel>
            <PanelHeader
              title="Build settings"
              hint="Applies to the next local or catalog build; each build starts from the original source."
              icon="tune"
            />
            <div className="grid gap-4 p-4 sm:grid-cols-2">
              <Slider
                label="Maximum clip length"
                value={maxSeconds}
                min={0}
                max={120}
                step={5}
                onChange={setMaxSeconds}
                format={(value) => (value === 0 ? "Full source" : `${value} s`)}
                hint="Zero keeps the source length. Short clips encode faster and loop more tightly."
              />
              <div className="space-y-2">
                <Field label="Pipeline">
                  <div className="space-y-1.5 rounded-sm border border-outline-variant/50 bg-surface-lowest/40 p-2.5 font-mono text-[9.5px] text-on-surface-variant/70">
                    <p><span className="text-outline">source</span> yt-dlp / local file</p>
                    <p><span className="text-outline">encode</span> H.264 + AAC · seamless blend</p>
                    <p><span className="text-outline">output</span> loop.mp4 + Lively library entry</p>
                    <p><span className="text-outline">apply</span> verified through Lively setwp</p>
                  </div>
                </Field>
                <div className="flex items-center gap-2">
                  <Badge tone={data.status.lively.installed ? "success" : "warning"} dot={data.status.lively.installed}>
                    Lively {data.status.lively.installed ? "ready" : "missing"}
                  </Badge>
                  <Badge tone={data.status.ffmpeg.available ? "success" : "danger"} dot={data.status.ffmpeg.available}>
                    FFmpeg {data.status.ffmpeg.available ? "ready" : "missing"}
                  </Badge>
                </div>
              </div>
            </div>
            <div className="border-t border-outline-variant/40 px-4 py-2.5">
              <p className="text-[10px] leading-4 text-on-surface-variant/55">
                A finished build can be applied directly. Cancelling writes <span className="font-mono">cancel.flag</span>; the builder removes its partial encode on the next check.
              </p>
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader title="Builder readiness" hint="Detected from the local toolchain." icon="sensors" />
            <div className="space-y-2 p-3 text-[11px]">
              {[
                { label: "FFmpeg", value: data.status.ffmpeg.available ? "Available" : "Missing", ok: data.status.ffmpeg.available },
                { label: "Lively", value: data.status.lively.installed ? data.status.lively.version ?? "Installed" : "Missing", ok: data.status.lively.installed },
                { label: "yt-dlp", value: data.diagnostics.find((item) => item.id === "ytdlp")?.status === "ready" ? "Available" : "Not found", ok: data.diagnostics.find((item) => item.id === "ytdlp")?.status === "ready" },
                { label: "Output", value: "Wallpapers\\<id>", ok: true },
              ].map((row) => (
                <div key={row.label} className="flex items-center justify-between gap-2 border-b border-outline-variant/30 pb-1.5 last:border-0">
                  <span className="text-outline">{row.label}</span>
                  <span className={cx("truncate text-right", row.ok ? "text-on-surface-variant" : "text-warning")}>{row.value}</span>
                </div>
              ))}
              {data.status.ffmpeg.path && (
                <div className="rounded-sm border border-outline-variant/40 bg-surface-lowest/40 p-2">
                  <p className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">FFmpeg path</p>
                  <p className="mt-0.5 break-all font-mono text-[8.5px] leading-4 text-on-surface-variant/60">{data.status.ffmpeg.path}</p>
                </div>
              )}
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Job log" hint="Tail of jobs.log, written by the builder." icon="description" action={<IconButton icon="folder_open" label="Open jobs log" size={14} onClick={() => execute("open_path", { path: `${data.status.root}\\jobs.log` }, { refresh: false })} />} />
            <div className="p-3">
              <pre className="scroll-area max-h-[190px] overflow-auto rounded-sm border border-outline-variant/40 bg-[#070C0E] p-2 font-mono text-[9px] leading-4 text-on-surface-variant/60">
                {active[0]?.logTail || finished[0]?.logTail || "No build activity yet."}
              </pre>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Catalog source" hint="Mavuika catalog entries without local files." icon="cloud_download" />
            <div className="space-y-1.5 p-2.5">
              {catalog.slice(0, 4).map((item) => (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => setTab("catalog")}
                  className="focus-ring flex w-full items-center gap-2 rounded-sm border border-outline-variant/40 bg-surface-lowest/30 px-2 py-1.5 text-left hover:border-primary/30"
                >
                  <span className="flex h-6 w-6 shrink-0 items-center justify-center rounded-sm border border-outline-variant/40 bg-surface-high text-primary/70">
                    <Icon name="smart_display" size={13} />
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-[10.5px] text-on-surface">{item.title}</span>
                    <span className="block truncate font-mono text-[8.5px] text-outline">{item.character ?? item.id} · {formatDuration(item.duration)}</span>
                  </span>
                  <Icon name="chevron_right" size={12} className="text-outline" />
                </button>
              ))}
              {catalog.length === 0 && <p className="py-2 text-center text-[10px] text-outline">No catalog entries missing local files.</p>}
              <Button size="sm" variant="outline" className="mt-1 w-full" iconRight="arrow_forward" onClick={() => setTab("catalog")}>
                Open catalog
              </Button>
            </div>
          </Panel>

          <div className="rounded-md border border-outline-variant/50 bg-surface-low/40 p-3">
            <div className="flex items-start gap-2">
              <Icon name="info" size={14} className="mt-0.5 text-outline" />
              <p className="text-[10px] leading-4 text-on-surface-variant/60">
                Builds can take several minutes. You can leave this page; progress is read from disk when you return. <Kbd>Esc</Kbd> closes dialogs, not builds.
              </p>
            </div>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
