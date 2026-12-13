import { useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { Button, IconButton } from "../components/ui/Button";
import { EmptyState, PageHeader, Panel } from "../components/ui/Surface";
import { SearchInput, Tabs } from "../components/ui/Controls";
import { WallpaperMedia } from "../components/desktop/WallpaperMedia";
import { formatBytes, formatDuration, cx } from "../lib/utils";
import type { WallpaperItem } from "../lib/types";

type Filter = "all" | "photo" | "video" | "local";

function sceneSubtitle(item: WallpaperItem): string {
  const parts = [item.origin === "sample" ? "Bundled scene" : item.origin === "local" ? "Local library" : "Catalog"];
  if (item.kind === "video" && item.duration) parts.push(formatDuration(item.duration));
  if (item.width && item.height) parts.push(`${item.width} × ${item.height}`);
  return parts.join(" · ");
}

export function DiscoverPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const refresh = useStudio((state) => state.refresh);
  const navigate = useNavigate();
  const [filter, setFilter] = useState<Filter>("all");
  const [query, setQuery] = useState("");
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [applying, setApplying] = useState<string | null>(null);

  const ready = useMemo(() => data.wallpapers.filter((item) => item.status === "ready" || item.status === "partial"), [data.wallpapers]);
  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return ready.filter((item) => {
      if (filter === "photo" && item.kind !== "photo") return false;
      if (filter === "video" && item.kind !== "video") return false;
      if (filter === "local" && item.origin !== "local") return false;
      if (!q) return true;
      return `${item.title} ${item.kind} ${item.origin} ${item.detail}`.toLowerCase().includes(q);
    });
  }, [ready, filter, query]);

  const featured = useMemo(() => {
    if (selectedId) return ready.find((item) => item.id === selectedId) ?? null;
    return [...ready].sort((a, b) => b.width * b.height - a.width * a.height)[0] ?? null;
  }, [ready, selectedId]);
  const cards = filtered.filter((item) => item.id !== featured?.id);

  const apply = async (item: WallpaperItem) => {
    setApplying(item.id);
    await execute("wallpaper_apply", { id: item.id }, { success: `Applied ${item.title}` });
    setApplying(null);
  };

  const reveal = (item: WallpaperItem) => {
    execute("open_path", { path: item.source }, { success: "Opened wallpaper location" });
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone="success" />
            Local catalog · {ready.length} ready scenes
          </>
        }
        title="Discover Wallpapers"
        description="Bundled scenes and your own local library, ready to apply. No remote feed is configured, so nothing here is telemetered or simulated."
        actions={
          <>
            <SearchInput wrapperClassName="w-[230px]" placeholder="Search scenes..." value={query} onChange={(event) => setQuery(event.target.value)} />
            <IconButton icon="refresh" label="Rescan wallpaper library" onClick={() => refresh()} />
            <Button icon="add_photo_alternate" onClick={() => navigate("/wallpapers")}>
              Import scene
            </Button>
          </>
        }
      />

      <div className="mt-4 flex flex-wrap items-center justify-between gap-3">
        <Tabs
          ariaLabel="Filter scenes"
          value={filter}
          onChange={(value) => {
            setFilter(value);
            setSelectedId(null);
          }}
          options={[
            { value: "all", label: "All scenes", count: ready.length },
            { value: "photo", label: "Photos", count: ready.filter((item) => item.kind === "photo").length },
            { value: "video", label: "Video loops", count: ready.filter((item) => item.kind === "video").length },
            { value: "local", label: "Local builds", count: ready.filter((item) => item.origin === "local").length },
          ]}
        />
        <p className="font-mono text-[10px] text-outline">
          {filtered.length} visible · catalog scanned {new Date().toLocaleTimeString()}
        </p>
      </div>

      {ready.length === 0 ? (
        <Panel className="mt-4">
          <EmptyState
            icon="wallpaper"
            title="No scenes on disk yet"
            description="Add a photo or build a video loop from the Downloads studio. Bundled Studio scenes appear after the backend installs its samples."
            action={<Button variant="primary" onClick={() => navigate("/downloads")}>Open Downloads</Button>}
          />
        </Panel>
      ) : (
        <>
          {featured && (
            <Panel className="mt-4 overflow-hidden">
              <div className="grid lg:grid-cols-[minmax(0,1.58fr)_minmax(320px,1fr)]">
                <div className="relative min-h-[260px] overflow-hidden bg-surface-high lg:min-h-[360px]">
                  <WallpaperMedia wallpaper={featured} video alt={`${featured.title} preview`} className="absolute inset-0" />
                  <div className="absolute inset-0 bg-gradient-to-t from-black/30 via-transparent to-black/20" />
                  <div className="absolute left-3 top-3 flex items-center gap-1.5">
                    <Badge tone="cyan" icon="star" className="backdrop-blur-md">
                      Featured
                    </Badge>
                    {featured.applied && <Badge tone="success" dot>Applied</Badge>}
                  </div>
                  <div className="absolute bottom-3 left-3 flex items-center gap-2">
                    <span className="rounded-sm border border-white/10 bg-black/45 px-1.5 py-1 font-mono text-[8px] uppercase tracking-[0.1em] text-white/70 backdrop-blur-md">
                      {featured.width} × {featured.height}
                    </span>
                    <span className="rounded-sm border border-white/10 bg-black/45 px-1.5 py-1 font-mono text-[8px] uppercase tracking-[0.1em] text-white/70 backdrop-blur-md">
                      {featured.kind === "video" ? formatDuration(featured.duration) : "Still"}
                    </span>
                  </div>
                </div>
                <div className="flex min-w-0 flex-col p-4 lg:p-5">
                  <Badge tone="muted" className="mb-2 self-start">
                    {featured.origin === "sample" ? "Studio collection" : featured.origin === "local" ? "Local library" : "Catalog"}
                  </Badge>
                  <h2 className="font-display text-headline-lg text-on-surface">{featured.title}</h2>
                  <p className="mt-1.5 text-body-sm leading-[18px] text-on-surface-variant/75">{sceneSubtitle(featured)}</p>
                  <div className="mt-4 grid grid-cols-2 gap-2">
                    {[
                      { label: "Format", value: featured.kind === "video" ? "Seamless video" : "Static image" },
                      { label: "File size", value: formatBytes(featured.bytes) },
                      { label: "Origin", value: featured.origin === "sample" ? "Bundled" : featured.origin },
                      { label: "Status", value: featured.status === "ready" ? "Ready" : "Partial" },
                    ].map((entry) => (
                      <div key={entry.label} className="rounded-sm border border-outline-variant/50 bg-surface-lowest/40 px-2.5 py-2">
                        <p className="font-mono text-[8px] uppercase tracking-[0.12em] text-outline">{entry.label}</p>
                        <p className="mt-0.5 truncate text-[11px] text-on-surface">{entry.value}</p>
                      </div>
                    ))}
                  </div>
                  <div className="mt-4">
                    <p className="mb-1.5 font-mono text-[8px] uppercase tracking-[0.12em] text-outline">Dominant accent</p>
                    <div className="flex items-center gap-2">
                      <span className="h-5 w-10 rounded-sm border border-white/10" style={{ background: featured.accent ?? "#22D3EE" }} />
                      <span className="font-mono text-[10px] text-on-surface-variant">{featured.accent ?? "Not extracted"}</span>
                    </div>
                  </div>
                  <div className="flex-1" />
                  <div className="mt-5 flex flex-wrap gap-2">
                    <Button
                      variant="primary"
                      icon="desktop_windows"
                      loading={applying === featured.id}
                      onClick={() => apply(featured)}
                    >
                      {featured.applied ? "Re-apply wallpaper" : "Apply wallpaper"}
                    </Button>
                    <Button icon="folder_open" onClick={() => reveal(featured)}>
                      Reveal
                    </Button>
                  </div>
                </div>
              </div>
            </Panel>
          )}

          <div className="mt-4 grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-3">
            {cards.map((item) => (
              <article
                key={item.id}
                className={cx(
                  "group overflow-hidden rounded-md border bg-surface-low/70 transition duration-100",
                  item.applied ? "border-primary/50" : "border-outline-variant/60 hover:border-primary/35",
                )}
              >
                <button
                  type="button"
                  onClick={() => setSelectedId(item.id)}
                  className="focus-ring relative block aspect-[16/10] w-full overflow-hidden bg-surface-high text-left"
                  aria-label={`Preview ${item.title}`}
                >
                  <WallpaperMedia wallpaper={item} className="transition duration-180 group-hover:scale-[1.02]" />
                  <div className="absolute inset-0 bg-gradient-to-t from-black/75 via-transparent to-transparent opacity-80" />
                  <div className="absolute left-2 top-2 flex gap-1.5">
                    {item.applied && <Badge tone="cyan" dot>Active</Badge>}
                    {item.status === "partial" && <Badge tone="warning">Partial</Badge>}
                  </div>
                  <div className="absolute bottom-2 right-2 flex gap-1.5">
                    <span className="rounded-sm border border-white/10 bg-black/40 px-1.5 py-0.5 font-mono text-[8px] text-white/65 backdrop-blur-sm">
                      {item.kind === "video" ? formatDuration(item.duration) : `${item.width}×${item.height}`}
                    </span>
                  </div>
                </button>
                <div className="p-3">
                  <div className="flex items-start justify-between gap-2">
                    <button type="button" onClick={() => setSelectedId(item.id)} className="min-w-0 text-left">
                      <h3 className="truncate text-title-sm text-on-surface">{item.title}</h3>
                      <p className="mt-0.5 truncate font-mono text-[9px] uppercase tracking-[0.06em] text-outline">
                        {item.origin === "sample" ? "Bundled sample" : item.origin === "local" ? "Local build" : "Catalog"} · {formatBytes(item.bytes)}
                      </p>
                    </button>
                    <IconButton
                      icon={item.applied ? "check" : "download_done"}
                      label={item.applied ? "Already applied" : `Apply ${item.title}`}
                      onClick={() => apply(item)}
                      disabled={applying === item.id}
                      active={item.applied}
                    />
                  </div>
                </div>
              </article>
            ))}
          </div>

          {filtered.length === 0 && (
            <Panel className="mt-4">
              <EmptyState icon="search_off" title="No scenes match this filter" description="Clear the search or switch categories to see the rest of the local catalog." />
            </Panel>
          )}
        </>
      )}
    </PageContainer>
  );
}
