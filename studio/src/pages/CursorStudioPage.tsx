import { useEffect, useMemo, useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { ColorField, Segmented, Toggle } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { fileUrl } from "../lib/bridge";
import { cx } from "../lib/utils";
import type { CursorPack } from "../lib/types";

const SIZE = 16;

const defaultRows = [
  "................",
  "..##............",
  "..###...........",
  "..####..........",
  "..#####.........",
  "..######........",
  "..#######.......",
  "..########......",
  "..#########.....",
  "..######........",
  "..###.###.......",
  "..##...###......",
  "..#.....###.....",
  ".........#####..",
  "................",
  "................",
];

function gridFromRows(rows: string[]): boolean[][] {
  return rows.map((row) => Array.from({ length: SIZE }, (_, x) => row[x] === "#"));
}

const emptyGrid = (): boolean[][] => Array.from({ length: SIZE }, () => Array.from({ length: SIZE }, () => false));

function PixelPreview({ grid, color, hotspot, size = 96, outline }: { grid: boolean[][]; color: string; hotspot: [number, number]; size?: number; outline?: boolean }) {
  return (
    <div
      className="relative grid overflow-hidden rounded-[2px] border border-white/10 bg-[#0B1113]"
      style={{ width: size, height: size, gridTemplateColumns: `repeat(${SIZE}, 1fr)`, gridTemplateRows: `repeat(${SIZE}, 1fr)` }}
      aria-hidden="true"
    >
      {grid.flatMap((row, y) =>
        row.map((cell, x) => (
          <span
            key={`${x}-${y}`}
            className="relative"
            style={{
              background: cell ? color : "transparent",
              boxShadow: cell && outline ? "inset 0 0 0 0.5px rgba(0,0,0,0.55)" : undefined,
            }}
          >
            {x === hotspot[0] && y === hotspot[1] && cell && <span className="absolute inset-[20%] rounded-full border border-black/70" />}
          </span>
        )),
      )}
    </div>
  );
}

export function CursorStudioPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const { cursors, settings, themes } = data;
  const themeAccent = themes.find((theme) => theme.name === settings.theme)?.accent ?? "#22D3EE";
  const [grid, setGrid] = useState<boolean[][]>(() => gridFromRows(defaultRows));
  const [undoStack, setUndoStack] = useState<boolean[][][]>([]);
  const [redoStack, setRedoStack] = useState<boolean[][][]>([]);
  const [tool, setTool] = useState<"brush" | "eraser" | "hotspot">("brush");
  const [color, setColor] = useState(themeAccent);
  const [outline, setOutline] = useState(true);
  const [hotspot, setHotspot] = useState<[number, number]>([1, 1]);
  const [painting, setPainting] = useState(false);
  const [saving, setSaving] = useState(false);
  const [applyingPack, setApplyingPack] = useState<string | null>(null);
  const [restoring, setRestoring] = useState<"" | "previous" | "windows">("");

  const packs = useMemo(() => {
    const grouped = new Map<string, CursorPack[]>();
    for (const pack of cursors) {
      const list = grouped.get(pack.name) ?? [];
      list.push(pack);
      grouped.set(pack.name, list);
    }
    return Array.from(grouped.entries()).map(([name, shapes]) => ({
      name,
      shapes: shapes.sort((a, b) => a.shape.localeCompare(b.shape)),
      active: shapes.some((shape) => shape.active),
      available: shapes.some((shape) => shape.available),
      previewPath: (shapes.find((shape) => shape.active) ?? shapes.find((shape) => shape.previewPath) ?? shapes[0])?.previewPath ?? null,
      bytes: shapes.reduce((sum, shape) => sum + shape.bytes, 0),
    }));
  }, [cursors]);

  const activePack = packs.find((pack) => pack.active);
  const [selectedPack, setSelectedPack] = useState(activePack?.name ?? packs[0]?.name ?? "");
  const selectedPackData = packs.find((pack) => pack.name === selectedPack);

  useEffect(() => {
    const stop = () => setPainting(false);
    window.addEventListener("pointerup", stop);
    return () => window.removeEventListener("pointerup", stop);
  }, []);

  const pushUndo = () => {
    setUndoStack((stack) => [...stack.slice(-29), grid.map((row) => [...row])]);
    setRedoStack([]);
  };

  const paintCell = (x: number, y: number) => {
    if (tool === "hotspot") {
      setHotspot([x, y]);
      return;
    }
    setGrid((current) => {
      if (current[y][x] === (tool === "brush")) return current;
      const next = current.map((row) => [...row]);
      next[y][x] = tool === "brush";
      return next;
    });
  };

  const undo = () => {
    setUndoStack((stack) => {
      if (!stack.length) return stack;
      const previous = stack[stack.length - 1];
      setRedoStack((redo) => [...redo, grid.map((row) => [...row])]);
      setGrid(previous);
      return stack.slice(0, -1);
    });
  };

  const redo = () => {
    setRedoStack((stack) => {
      if (!stack.length) return stack;
      const next = stack[stack.length - 1];
      setUndoStack((undo) => [...undo, grid.map((row) => [...row])]);
      setGrid(next);
      return stack.slice(0, -1);
    });
  };

  const clear = () => {
    pushUndo();
    setGrid(emptyGrid());
  };

  const saveAndApply = async () => {
    if (!grid.flat().some(Boolean)) {
      toast("Draw at least one pixel first", "error");
      return;
    }
    setSaving(true);
    const result = await execute(
      "cursor_save_drawn",
      {
        cells: grid.map((row) => row.map((cell) => (cell ? 1 : 0))),
        color,
        hotspot,
        outline,
        apply: true,
      },
      { success: "Drawn cursor saved and applied" },
    );
    setSaving(false);
    if (result) {
      setSelectedPack("Drawn");
    }
  };

  const applyPack = async (pack: string, shape = "Classic") => {
    const key = `${pack}-${shape}`;
    setApplyingPack(key);
    const result = await execute<{ verified: boolean; scheme: string }>(
      "cursor_apply",
      { name: pack, shape },
      { refresh: false },
    );
    if (result) {
      toast(`Cursor applied: ${pack}${shape === "Classic" ? "" : ` ${shape}`}`, "success", "HKCU cursor values were read back after the change.");
      await useStudio.getState().refresh();
    }
    setApplyingPack(null);
  };

  const restore = async (mode: "previous" | "windows") => {
    setRestoring(mode);
    const result = await execute<{ restored: boolean; verified: boolean; detail?: string; backup?: string }>(
      "cursor_restore",
      { mode },
      { refresh: false },
    );
    if (result) {
      toast(
        mode === "previous" ? "Previous cursor scheme restored" : "Original Windows cursor backup imported",
        "success",
        result.detail ?? result.backup,
      );
      await useStudio.getState().refresh();
    }
    setRestoring("");
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={settings.cursor ? "success" : "muted"} />
            Active: {settings.cursor ? `${settings.cursor} ${settings.cursorShape === "Classic" ? "" : `· ${settings.cursorShape}`}` : "Windows default"}
          </>
        }
        title="Cursor Studio"
        description="Draw a pixel-accurate pointer, set its hotspot, and write a real Windows .cur file. Pack thumbnails are decoded from the installed files, and every apply is read back from HKCU."
        actions={
          <>
            <Button icon="settings_backup_restore" loading={restoring === "previous"} onClick={() => restore("previous")}>Restore previous</Button>
            <Button variant="primary" icon="save" loading={saving} onClick={saveAndApply}>Save & apply drawn cursor</Button>
          </>
        }
      />

      <div className="mt-5 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
        <div className="min-w-0 space-y-4">
          <Panel>
            <PanelHeader
              title="16 × 16 pixel cursor editor"
              hint="Brush paints, eraser removes, hotspot places the click origin."
              icon="edit"
              action={
                <div className="flex items-center gap-1">
                  <IconButton icon="undo" label="Undo" size={15} disabled={!undoStack.length} onClick={undo} />
                  <IconButton icon="redo" label="Redo" size={15} disabled={!redoStack.length} onClick={redo} />
                  <IconButton icon="delete_sweep" label="Clear canvas" size={15} onClick={clear} />
                </div>
              }
            />
            <div className="flex flex-col gap-4 p-4 lg:flex-row">
              <div className="flex flex-col items-center">
                <div
                  className="touch-none select-none rounded-md border border-outline-variant/70 bg-[#070C0E] p-2 shadow-inner"
                  onPointerLeave={() => setPainting(false)}
                >
                  <div className="grid gap-px" style={{ gridTemplateColumns: `repeat(${SIZE}, 22px)` }} role="grid" aria-label="16 by 16 cursor pixel grid">
                    {grid.map((row, y) =>
                      row.map((cell, x) => {
                        const isHotspot = hotspot[0] === x && hotspot[1] === y;
                        return (
                          <button
                            key={`${x}-${y}`}
                            type="button"
                            role="gridcell"
                            aria-label={`Pixel ${x + 1}, ${y + 1}${cell ? " filled" : " empty"}${isHotspot ? ", hotspot" : ""}`}
                            aria-pressed={cell}
                            onPointerDown={(event) => {
                              event.preventDefault();
                              setPainting(true);
                              if (tool !== "hotspot") pushUndo();
                              paintCell(x, y);
                            }}
                            onPointerEnter={() => painting && paintCell(x, y)}
                            className={cx(
                              "relative h-[22px] w-[22px] rounded-[1px] border transition-colors duration-75",
                              cell ? "border-white/10" : "border-outline-variant/25 bg-surface-low/40 hover:bg-surface-high/60",
                              tool === "hotspot" && "cursor-crosshair",
                            )}
                            style={cell ? { background: color, boxShadow: outline ? "inset 0 0 0 1px rgba(0,0,0,0.5)" : undefined } : undefined}
                          >
                            {isHotspot && (
                              <span className="pointer-events-none absolute inset-0 flex items-center justify-center">
                                <span className="h-[7px] w-[7px] rounded-full border border-white bg-black/70 shadow" />
                              </span>
                            )}
                          </button>
                        );
                      }),
                    )}
                  </div>
                </div>
                <div className="mt-2 flex w-full items-center justify-between font-mono text-[9px] text-outline">
                  <span>Hotspot: {hotspot[0]}, {hotspot[1]}</span>
                  <span>{grid.flat().filter(Boolean).length} px filled</span>
                </div>
              </div>

              <div className="flex min-w-0 flex-1 flex-col gap-3">
                <div>
                  <p className="label-caps mb-1.5 text-[9px]">Tool</p>
                  <Segmented
                    label="Cursor drawing tool"
                    value={tool}
                    onChange={setTool}
                    options={[
                      { value: "brush", label: "Brush", icon: "brush" },
                      { value: "eraser", label: "Eraser", icon: "ink_eraser" },
                      { value: "hotspot", label: "Hotspot", icon: "gps_fixed" },
                    ]}
                  />
                </div>
                <ColorField label="Cursor color" value={color} onChange={setColor} />
                <div className="flex flex-wrap gap-1.5">
                  {[themeAccent, "#F5F5F5", "#FFB13B", "#FF6E28", "#A855F7", "#38BDF8"].map((swatch) => (
                    <button
                      key={swatch}
                      type="button"
                      onClick={() => setColor(swatch)}
                      aria-label={`Use ${swatch}`}
                      className={cx("h-5 w-5 rounded-sm border transition", color === swatch ? "border-white ring-1 ring-primary" : "border-white/15 hover:border-white/40")}
                      style={{ background: swatch }}
                    />
                  ))}
                </div>
                <div className="flex items-center justify-between rounded-sm border border-outline-variant/50 bg-surface-lowest/40 px-2.5 py-2">
                  <div>
                    <p className="text-[11px] text-on-surface">Dark pixel outline</p>
                    <p className="text-[9px] text-outline">Keeps the pointer readable on bright wallpapers.</p>
                  </div>
                  <Toggle label="Dark pixel outline" checked={outline} onChange={setOutline} />
                </div>
                <div className="rounded-sm border border-outline-variant/50 bg-surface-lowest/40 p-2.5">
                  <p className="label-caps mb-2 text-[9px]">Actual size</p>
                  <div className="flex items-end gap-4">
                    <PixelPreview grid={grid} color={color} hotspot={hotspot} size={32} outline={outline} />
                    <PixelPreview grid={grid} color={color} hotspot={hotspot} size={64} outline={outline} />
                    <div className="flex-1">
                      <p className="text-[10px] text-on-surface-variant/60">32 × 32 cursor bitmap</p>
                      <p className="mt-0.5 font-mono text-[9px] text-outline">Hotspot scaled from the 16 × 16 grid</p>
                    </div>
                  </div>
                </div>
                <Button variant="primary" icon="save" className="mt-auto" loading={saving} onClick={saveAndApply}>
                  Save drawn pack & apply
                </Button>
              </div>
            </div>
            <div className="flex items-center justify-between border-t border-outline-variant/40 px-4 py-2.5">
              <p className="text-[10px] text-on-surface-variant/55">Writes Cursors\Drawn\Arrow.cur and updates HKCU cursor values.</p>
              <Badge tone="cyan">Per-user · no elevation</Badge>
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="Installed cursor packs"
              hint="Scanned from Documents\Teshii\Cursors. Select a pack, then apply the shape you want."
              icon="folder_open"
              action={<Badge tone="muted">{packs.length} packs</Badge>}
            />
            <div className="grid gap-2 p-3 sm:grid-cols-2">
              {packs.map((pack) => (
                <button
                  key={pack.name}
                  type="button"
                  onClick={() => setSelectedPack(pack.name)}
                  className={cx(
                    "focus-ring flex items-center gap-2.5 rounded-md border p-2.5 text-left transition",
                    selectedPack === pack.name ? "border-primary/55 bg-primary/[0.06]" : "border-outline-variant/55 bg-surface-lowest/30 hover:border-primary/30",
                  )}
                >
                  <span className="relative flex h-10 w-10 shrink-0 items-center justify-center overflow-hidden rounded-sm border border-outline-variant/50 bg-[#0B1113]">
                    {pack.previewPath ? (
                      <img
                        src={fileUrl(pack.previewPath)}
                        alt={`${pack.name} cursor preview`}
                        loading="lazy"
                        className="h-full w-full object-cover"
                      />
                    ) : (
                      <Icon name="arrow_selector_tool" size={17} className="text-primary" />
                    )}
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="flex items-center gap-1.5">
                      <span className="truncate text-[11.5px] font-semibold text-on-surface">{pack.name}</span>
                      {pack.active && <Badge tone="cyan" dot>Active</Badge>}
                    </span>
                    <span className="block font-mono text-[9px] text-outline">{pack.shapes.length} shapes</span>
                  </span>
                  <Icon name="chevron_right" size={14} className="text-outline" />
                </button>
              ))}
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          {selectedPackData && (
            <Panel>
              <PanelHeader title={selectedPackData.name} hint="Apply a specific cursor shape." icon="arrow_selector_tool" />
              <div className="space-y-1.5 p-3">
                {selectedPackData.shapes.map((shape) => (
                  <div key={shape.shape} className="flex items-center gap-2 rounded-sm border border-outline-variant/40 bg-surface-lowest/30 px-2 py-1.5">
                    <span className="flex h-8 w-8 items-center justify-center overflow-hidden rounded-sm border border-outline-variant/40 bg-[#0B1113] text-primary/80">
                      {shape.previewPath ? (
                        <img src={fileUrl(shape.previewPath)} alt={`${shape.name} ${shape.shape} cursor preview`} loading="lazy" className="h-full w-full object-cover" />
                      ) : (
                        <Icon name="near_me" size={13} />
                      )}
                    </span>
                    <div className="min-w-0 flex-1">
                      <p className="text-[11px] text-on-surface">{shape.shape}</p>
                      <p className="font-mono text-[8.5px] text-outline">{shape.available ? "Ready" : "Files missing"}</p>
                    </div>
                    {shape.active && <Badge tone="cyan" dot>Live</Badge>}
                    <Button size="sm" variant={shape.active ? "outline" : "secondary"} disabled={!shape.available} loading={applyingPack === `${shape.name}-${shape.shape}`} onClick={() => applyPack(shape.name, shape.shape)}>
                      {shape.active ? "Applied" : "Apply"}
                    </Button>
                  </div>
                ))}
              </div>
            </Panel>
          )}

          <Panel>
            <PanelHeader title="Cursor state" hint="Read from settings.json and HKCU." icon="sensors" />
            <div className="space-y-2 p-3 text-[11px]">
              {[
                ["Preset", settings.cursor || "Windows default"],
                ["Shape", settings.cursorShape],
                ["Packs indexed", String(packs.length)],
                ["Active pack", activePack?.name ?? "None"],
                ["Admin required", "No"],
              ].map(([label, value]) => (
                <div key={label} className="flex items-center justify-between gap-2 border-b border-outline-variant/30 pb-1.5 last:border-0">
                  <span className="text-outline">{label}</span>
                  <span className="text-on-surface-variant">{value}</span>
                </div>
              ))}
              <div className="grid grid-cols-2 gap-2 pt-1">
                <Button size="sm" variant="outline" icon="history" loading={restoring === "previous"} onClick={() => restore("previous")}>
                  Previous
                </Button>
                <Button size="sm" variant="outline" icon="settings_backup_restore" loading={restoring === "windows"} onClick={() => restore("windows")}>
                  Windows backup
                </Button>
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Drawing tips" icon="lightbulb" />
            <ul className="space-y-2 p-3 text-[10.5px] leading-4 text-on-surface-variant/65">
              <li className="flex gap-2"><Icon name="circle" size={7} className="mt-1 text-primary" />Place the hotspot on the exact pixel that should click.</li>
              <li className="flex gap-2"><Icon name="circle" size={7} className="mt-1 text-primary" />Leave a transparent 1px rim for clean edges at 125–200% DPI.</li>
              <li className="flex gap-2"><Icon name="circle" size={7} className="mt-1 text-primary" />Apply is per-user and immediate; restore uses the saved Windows scheme.</li>
            </ul>
          </Panel>

          <div className="rounded-md border border-outline-variant/50 bg-surface-low/40 p-3">
            <div className="flex items-start gap-2">
              <Icon name="info" size={14} className="mt-0.5 text-outline" />
              <p className="text-[10px] leading-4 text-on-surface-variant/60">
                Imported packs are read from the rest of the Cursor Library. Studio does not download cursor packs from untrusted sources.
              </p>
            </div>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
