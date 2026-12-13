import { useMemo, useState } from "react";
import { useNavigate } from "react-router-dom";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, EmptyState } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, Kbd, StatusDot } from "../components/ui/Feedback";
import { SearchInput, Select, Tabs } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { WallpaperMedia } from "../components/desktop/WallpaperMedia";
import { copyText, fileUrl, isTauri, pickFile } from "../lib/bridge";
import { formatBytes, formatDate, formatDuration, cx } from "../lib/utils";
import type { WallpaperItem } from "../lib/types";

type KindFilter = "all" | "photo" | "video" | "catalog";
type SortMode = "recent" | "name" | "size" | "resolution";

function statusBadge(item: WallpaperItem) {
  if (item.status === "ready") return <Badge tone="success" dot>Ready</Badge>;
  if (item.status === "partial") return <Badge tone="warning">Partial</Badge>;
  if (item.status === "downloading") return <Badge tone="cyan" dot>Building</Badge>;
  if (item.status === "failed") return <Badge tone="danger">Failed</Badge>;
  return <Badge tone="muted">Not built</Badge>;
}

export function WallpaperLibraryPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const refresh = useStudio((state) => state.refresh);
  const toast = useStudio((state) => state.toast);
  const navigate = useNavigate();
  const [query, setQuery] = useState("");
  const [kind, setKind] = useState<KindFilter>("all");
  const [sort, setSort] = useState<SortMode>("recent");
  const [view, setView] = useState<"grid" | "list">("grid");
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [applying, setApplying] = useState<string | null>(null);
  const [videoPreview, setVideoPreview] = useState(true);

  const wallpapers = data.wallpapers;
  const counts = useMemo(
    () => ({
      all: wallpapers.length,
      photo: wallpapers.filter((item) => item.kind === "photo").length,
      video: wallpapers.filter((item) => item.kind === "video").length,
      catalog: wallpapers.filter((item) => item.origin === "catalog").length,
    }),
    [wallpapers],
  );

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    const result = wallpapers.filter((item) => {
      if (kind === "photo" && item.kind !== "photo") return false;
      if (kind === "video" && item.kind !== "video") return false;
      if (kind === "catalog" && item.origin !== "catalog") return false;
      if (!q) return true;
      return `${item.title} ${item.source} ${item.detail}`.toLowerCase().includes(q);
    });
    return result.sort((a, b) => {
      if (sort === "name") return a.title.localeCompare(b.title);
      if (sort === "size") return b.bytes - a.bytes;
      if (sort === "resolution") return b.width * b.height - a.width * a.height;
      return (b.createdAt ?? "").localeCompare(a.createdAt ?? "");
    });
  }, [wallpapers, kind, query, sort]);

  const selected = wallpapers.find((item) => item.id === selectedId) ?? filtered[0] ?? wallpapers[0] ?? null;
  const selectedSource = fileUrl(selected?.source);

  const apply = async (item: WallpaperItem) => {
    if (item.status === "not_downloaded") {
      navigate("/downloads");
      return;
    }
    setApplying(item.id);
    await execute("wallpaper_apply", { id: item.id }, { success: `Applied ${item.title}` });
    setApplying(null);
  };

  const importPhoto = async () => {
    if (!isTauri) {
      toast("Native file picking needs the desktop app", "info", "The browser dev shell cannot read absolute Windows paths. Run the Tauri app to import photos.");
      return;
    }
    const path = await pickFile("image");
    if (!path) return;
    await execute("wallpaper_import_photo", { path }, { success: "Photo imported and applied" });
  };

  const reveal = (item: WallpaperItem) => {
    execute("open_path", { path: item.source }, { success: "Opened wallpaper location" });
  };

  const copyPath = async (item: WallpaperItem) => {
    const copied = await copyText(item.source);
    toast(copied ? "Path copied" : "Clipboard unavailable", copied ? "success" : "error", item.source);
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone="success" />
            {wallpapers.length} indexed · {formatBytes(data.status.storage.libraryBytes)} on disk
          </>
        }
        title="Wallpaper Library"
        description="Every scene Studio can see, with real metadata, apply actions, and a preview that uses the actual media file."
        actions={
          <>
            <IconButton icon="refresh" label="Rescan library" onClick={() => refresh()} />
            <Button icon="movie" onClick={() => navigate("/downloads")}>
              Build video loop
            </Button>
            <Button variant="primary" icon="add_photo_alternate" onClick={importPhoto}>
              Import photo
            </Button>
          </>
        }
      />

      <div className="mt-4 flex flex-wrap items-center gap-2">
        <SearchInput
          wrapperClassName="w-full sm:w-[260px]"
          placeholder="Search title or path..."
          value={query}
          onChange={(event) => setQuery(event.target.value)}
        />
        <Tabs
          ariaLabel="Wallpaper type"
          value={kind}
          onChange={setKind}
          options={[
            { value: "all", label: "All", count: counts.all },
            { value: "photo", label: "Photos", count: counts.photo },
            { value: "video", label: "Video", count: counts.video },
            { value: "catalog", label: "Catalog", count: counts.catalog },
          ]}
        />
        <div className="ml-auto flex items-center gap-2">
          <Select aria-label="Sort wallpapers" value={sort} onChange={(event) => setSort(event.target.value as SortMode)} className="w-[140px]">
            <option value="recent">Recently added</option>
            <option value="name">Name A–Z</option>
            <option value="size">File size</option>
            <option value="resolution">Resolution</option>
          </Select>
          <div className="flex rounded border border-outline-variant/70 bg-surface-lowest/60 p-0.5">
            <IconButton icon="grid_view" label="Grid view" size={15} active={view === "grid"} onClick={() => setView("grid")} className="h-6 w-7" />
            <IconButton icon="view_list" label="List view" size={15} active={view === "list"} onClick={() => setView("list")} className="h-6 w-7" />
          </div>
        </div>
      </div>

      <div className="mt-4 grid grid-cols-1 gap-4 xl:grid-cols-[minmax(0,1fr)_320px]">
        <div className="min-w-0">
          {filtered.length === 0 ? (
            <Panel>
              <EmptyState
                icon="photo_library"
                title="No wallpapers match"
                description="Change the filter or clear the search. Import a photo or build a video loop to add more scenes."
                action={<Button onClick={() => { setQuery(""); setKind("all"); }}>Clear filters</Button>}
              />
            </Panel>
          ) : view === "grid" ? (
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 2xl:grid-cols-3">
              {filtered.map((item) => (
                <article
                  key={item.id}
                  className={cx(
                    "group overflow-hidden rounded-md border bg-surface-low/70 transition duration-100",
                    selected?.id === item.id ? "border-primary/60 shadow-[0_0_0_1px_rgba(34,211,238,0.12)]" : "border-outline-variant/60 hover:border-primary/30",
                  )}
                >
                  <button
                    type="button"
                    onClick={() => setSelectedId(item.id)}
                    className="focus-ring relative block aspect-[16/10] w-full overflow-hidden bg-surface-high text-left"
                    aria-label={`Select ${item.title}`}
                  >
                    <WallpaperMedia wallpaper={item} className="transition duration-180 group-hover:scale-[1.02]" />
                    <div className="absolute inset-0 bg-gradient-to-t from-black/70 via-transparent to-transparent" />
                    <div className="absolute left-2 top-2 flex gap-1.5">{statusBadge(item)}</div>
                    {item.applied && <div className="absolute right-2 top-2"><Badge tone="cyan" dot>Active</Badge></div>}
                    <div className="absolute inset-x-2 bottom-2 flex items-center justify-between">
                      <span className="font-mono text-[8px] uppercase tracking-[0.08em] text-white/65">
                        {item.kind === "video" ? formatDuration(item.duration) : `${item.width} × ${item.height}`}
                      </span>
                      <span className="font-mono text-[8px] text-white/55">{formatBytes(item.bytes)}</span>
                    </div>
                  </button>
                  <div className="flex items-center justify-between gap-2 p-2.5">
                    <button type="button" className="min-w-0 text-left" onClick={() => setSelectedId(item.id)}>
                      <h3 className="truncate text-title-sm text-on-surface">{item.title}</h3>
                      <p className="mt-0.5 truncate font-mono text-[9px] uppercase tracking-[0.05em] text-outline">{item.origin} · {item.kind}</p>
                    </button>
                    <Button
                      size="sm"
                      variant={item.applied ? "outline" : "secondary"}
                      icon={item.applied ? "check" : item.status === "not_downloaded" ? "download" : "desktop_windows"}
                      loading={applying === item.id}
                      onClick={() => apply(item)}
                    >
                      {item.applied ? "Applied" : item.status === "not_downloaded" ? "Build" : "Apply"}
                    </Button>
                  </div>
                </article>
              ))}
            </div>
          ) : (
            <Panel className="overflow-hidden">
              <div className="divide-y divide-outline-variant/40">
                {filtered.map((item) => (
                  <div
                    key={item.id}
                    className={cx("flex items-center gap-3 px-3 py-2.5 transition", selected?.id === item.id ? "bg-primary/[0.06]" : "hover:bg-surface-high/40")}
                  >
                    <button type="button" onClick={() => setSelectedId(item.id)} className="relative h-11 w-[72px] shrink-0 overflow-hidden rounded-sm border border-outline-variant/60 bg-surface-high">
                      <WallpaperMedia wallpaper={item} />
                    </button>
                    <button type="button" onClick={() => setSelectedId(item.id)} className="min-w-0 flex-1 text-left">
                      <div className="flex items-center gap-2">
                        <h3 className="truncate text-title-sm text-on-surface">{item.title}</h3>
                        {statusBadge(item)}
                        {item.applied && <Badge tone="cyan" dot>Active</Badge>}
                      </div>
                      <p className="mt-0.5 truncate font-mono text-[9px] uppercase tracking-[0.05em] text-outline">
                        {item.kind} · {item.width}×{item.height} · {formatBytes(item.bytes)} · {item.origin}
                      </p>
                    </button>
                    <div className="hidden shrink-0 items-center gap-1 sm:flex">
                      <IconButton icon="folder_open" label="Reveal file" onClick={() => reveal(item)} />
                      <Button size="sm" icon={item.status === "not_downloaded" ? "download" : "desktop_windows"} onClick={() => apply(item)}>Apply</Button>
                    </div>
                  </div>
                ))}
              </div>
            </Panel>
          )}
        </div>

        <aside className="xl:sticky xl:top-4 xl:self-start">
          {selected ? (
            <Panel className="overflow-hidden">
              <PanelHeader
                title="Scene inspector"
                hint={`${filtered.length} matching · ${wallpapers.length} total`}
                icon="info"
                action={<IconButton icon="close" label="Clear selection" onClick={() => setSelectedId(null)} />}
              />
              <div className="relative aspect-video overflow-hidden bg-surface-high">
                <WallpaperMedia wallpaper={selected} video={videoPreview && selected.kind === "video"} alt={`${selected.title} preview`} className="absolute inset-0" />
                {selected.kind === "video" && selected.status === "ready" && (
                  <button
                    type="button"
                    onClick={() => setVideoPreview((current) => !current)}
                    className="absolute bottom-2 right-2 flex items-center gap-1 rounded-sm border border-white/10 bg-black/55 px-1.5 py-1 font-mono text-[8px] uppercase tracking-[0.08em] text-white/70 backdrop-blur-md hover:text-white"
                  >
                    <Icon name={videoPreview ? "pause" : "play_arrow"} size={11} />
                    {videoPreview ? "Pause" : "Play"}
                  </button>
                )}
                <div className="absolute left-2 top-2 flex gap-1.5">{statusBadge(selected)}</div>
              </div>
              <div className="p-3.5">
                <div className="flex items-start justify-between gap-2">
                  <div className="min-w-0">
                    <h2 className="truncate font-display text-headline-md text-on-surface" title={selected.title}>{selected.title}</h2>
                    <p className="mt-0.5 text-[10.5px] text-on-surface-variant/60">{selected.detail || "No extra metadata"}</p>
                  </div>
                  <Badge tone="muted">{selected.kind}</Badge>
                </div>

                <dl className="mt-3 space-y-1.5 text-[11px]">
                  {[
                    ["Resolution", `${selected.width} × ${selected.height}`],
                    ["Duration", selected.kind === "video" ? formatDuration(selected.duration) : "Still image"],
                    ["File size", formatBytes(selected.bytes)],
                    ["Source", selected.origin === "sample" ? "Bundled Studio scene" : selected.origin],
                    ["Indexed", formatDate(selected.createdAt)],
                  ].map(([label, value]) => (
                    <div key={label} className="flex items-center justify-between gap-2 border-b border-outline-variant/30 pb-1.5 last:border-0 last:pb-0">
                      <dt className="text-outline">{label}</dt>
                      <dd className="truncate text-on-surface-variant">{value}</dd>
                    </div>
                  ))}
                </dl>

                <div className="mt-3 rounded-sm border border-outline-variant/50 bg-surface-lowest/40 p-2">
                  <div className="flex items-center justify-between">
                    <span className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">Source path</span>
                    <button type="button" onClick={() => copyPath(selected)} className="focus-ring flex items-center gap-1 font-mono text-[8px] text-primary hover:underline">
                      <Icon name="content_copy" size={10} /> Copy
                    </button>
                  </div>
                  <p className="mt-1 break-all font-mono text-[9px] leading-4 text-on-surface-variant/70">{selected.source}</p>
                </div>

                <div className="mt-3 flex items-center gap-2">
                  <span className="h-5 w-10 rounded-sm border border-white/10" style={{ background: selected.accent ?? "#22D3EE" }} />
                  <div>
                    <p className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">Dominant accent</p>
                    <p className="font-mono text-[10px] text-on-surface-variant">{selected.accent ?? "Not extracted"}</p>
                  </div>
                </div>

                <div className="mt-4 grid grid-cols-2 gap-2">
                  <Button
                    variant="primary"
                    className="col-span-2"
                    icon={selected.applied ? "check_circle" : "desktop_windows"}
                    loading={applying === selected.id}
                    onClick={() => apply(selected)}
                  >
                    {selected.applied ? "Re-apply to desktop" : "Apply to desktop"}
                  </Button>
                  <Button icon="folder_open" onClick={() => reveal(selected)}>Reveal</Button>
                  <Button icon="movie" onClick={() => navigate("/downloads")}>Build loop</Button>
                </div>
                <p className="mt-2 text-center text-[9.5px] text-outline">
                  {selectedSource ? "Preview reads the actual file." : "Preview unavailable."} <Kbd>Enter</Kbd> applies.
                </p>
              </div>
            </Panel>
          ) : (
            <Panel>
              <EmptyState icon="touch_app" title="Select a scene" description="Pick any wallpaper to inspect its real file metadata and actions." />
            </Panel>
          )}
        </aside>
      </div>
    </PageContainer>
  );
}
