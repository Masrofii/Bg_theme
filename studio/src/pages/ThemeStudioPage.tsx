import { useMemo, useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Field, Divider } from "../components/ui/Surface";
import { Button } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { ColorField, ToggleRow } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { DesktopPreview } from "../components/desktop/DesktopPreview";
import { rgbTriplet, rgbTripletToHex, isHex, cx } from "../lib/utils";
import type { ThemePreset } from "../lib/types";

const swatchOrder: { key: "accent" | "gold" | "panel" | "text"; label: string }[] = [
  { key: "accent", label: "Accent" },
  { key: "gold", label: "Signal" },
  { key: "panel", label: "Panel" },
  { key: "text", label: "Text" },
];

export function ThemeStudioPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const { themes, settings, wallpapers, widgets, crosshair, shell } = data;
  const activeWallpaper = wallpapers.find((item) => item.applied) ?? wallpapers[0] ?? null;
  const [selected, setSelected] = useState(() =>
    settings.theme && themes.some((theme) => theme.name === settings.theme)
      ? settings.theme
      : themes[0]?.name ?? "Crimson",
  );
  const [previewLayers, setPreviewLayers] = useState({ taskbar: true, widgets: true, crosshair: false });
  const [applying, setApplying] = useState(false);
  const [extracting, setExtracting] = useState(false);
  const [custom, setCustom] = useState(() => {
    const saved = settings.customPalette;
    return {
      accent: saved ? rgbTripletToHex(saved.red) : "#22D3EE",
      gold: saved ? rgbTripletToHex(saved.gold) : "#B8EBF7",
      panel: saved ? rgbTripletToHex(saved.panel) : "#161D1E",
    };
  });

  const selectedTheme = themes.find((theme) => theme.name === selected) ?? themes[0];
  const customTheme = selected === "Custom";
  const previewAccent = customTheme && isHex(custom.accent) ? custom.accent : selectedTheme?.accent ?? "#22D3EE";
  const enabledWidgets = widgets.filter((widget) => widget.enabled).length;

  const tokens = useMemo(
    () => [
      { label: "Primary", hex: previewAccent },
      { label: "Signal", hex: customTheme ? custom.gold : selectedTheme?.gold ?? "#B8EBF7" },
      { label: "Panel", hex: customTheme ? custom.panel : selectedTheme?.panel ?? "#161D1E" },
      { label: "Text", hex: selectedTheme?.text ?? "#DDE4E5" },
    ],
    [customTheme, custom, previewAccent, selectedTheme],
  );

  const applyTheme = async () => {
    setApplying(true);
    await execute(
      "theme_apply",
      {
        name: selected,
        custom: customTheme
          ? {
              red: rgbTriplet(custom.accent, 255),
              gold: rgbTriplet(custom.gold, 255),
              panel: rgbTriplet(custom.panel, 188),
            }
          : null,
      },
      { success: `Theme applied: ${selected}` },
    );
    setApplying(false);
  };

  const extract = async () => {
    setExtracting(true);
    const result = await execute<{ accent: string; gold: string; panel: string; hex: string }>("theme_extract", {}, { refresh: false });
    setExtracting(false);
    if (!result) return;
    setCustom({
      accent: rgbTripletToHex(result.accent),
      gold: rgbTripletToHex(result.gold),
      panel: rgbTripletToHex(result.panel),
    });
    setSelected("Custom");
    toast("Palette extracted from the active wallpaper", "success", `Dominant accent ${result.hex}`);
  };

  const updateSetting = (key: "autoTheme" | "autoCursor" | "autoCrosshair" | "startAccent", value: boolean) => {
    execute("settings_update", { [key]: value }, { success: value ? "Setting enabled" : "Setting disabled" });
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone="cyan" pulse />
            {selectedTheme?.builtIn ? "Built-in palette" : "Custom palette"}
          </>
        }
        title="Theme Studio"
        description="Tune Obsidian Fluent accents, then push the same palette across widgets, Start, cursor tint, and the crosshair."
        actions={
          <>
            <Button icon="colorize" loading={extracting} onClick={extract}>
              Extract from wallpaper
            </Button>
            <Button variant="primary" icon="palette" loading={applying} onClick={applyTheme}>
              Apply Theme
            </Button>
          </>
        }
      />

      <div className="mt-5 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
        <div className="min-w-0 space-y-4">
          <DesktopPreview
            wallpaper={activeWallpaper}
            accent={previewAccent}
            resolution={data.status.resolution}
            taskbar={{ enabled: previewLayers.taskbar, style: "acrylic", alignment: "center", color: previewAccent, showSearch: true, showWidgets: true }}
            widgets={{ enabled: previewLayers.widgets, clock: true, system: true, visualizer: true }}
            start={{ open: false, layout: "grid", pinned: data.start.pinned, suggestions: data.start.suggestionsEnabled }}
            crosshair={previewLayers.crosshair ? crosshair : null}
            cursor={{ enabled: true, color: previewAccent }}
            className="min-h-[280px]"
          >
            <div className="absolute right-2.5 top-2.5 z-20 flex items-center gap-1.5 rounded-sm border border-white/10 bg-black/40 px-2 py-1 backdrop-blur-md">
              <Icon name="palette" size={11} className="text-white/55" />
              <span className="font-mono text-[8px] uppercase tracking-[0.1em] text-white/65">{selected}</span>
            </div>
          </DesktopPreview>

          <Panel>
            <PanelHeader
              title="Palette presets"
              hint="Built from the Studio theme registry and the same settings Windows widgets consume."
              icon="style"
              action={<Badge tone="muted">{themes.length} presets</Badge>}
            />
            <div className="grid grid-cols-2 gap-2 p-3 sm:grid-cols-3 lg:grid-cols-4">
              {themes.map((theme) => (
                <ThemeCard key={theme.name} theme={theme} active={selected === theme.name} onSelect={() => setSelected(theme.name)} />
              ))}
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title={customTheme ? "Custom palette" : "Palette tuning"}
              hint={
                customTheme
                  ? "These values write directly into widgets.json, the Rainmeter palette include, Start accent, cursor tint, and crosshair."
                  : "Select Custom to edit raw colors. Presets stay immutable."
              }
              icon="tune"
              action={
                customTheme ? (
                  <Badge tone="cyan" dot>Editing</Badge>
                ) : (
                  <Button size="sm" variant="outline" icon="edit" onClick={() => setSelected("Custom")}>
                    Customize
                  </Button>
                )
              }
            />
            <div className="grid gap-4 p-4 sm:grid-cols-2">
              <ColorField label="Accent / signal red" value={custom.accent} onChange={(value) => setCustom((current) => ({ ...current, accent: value }))} disabled={!customTheme} />
              <ColorField label="Highlight / gold" value={custom.gold} onChange={(value) => setCustom((current) => ({ ...current, gold: value }))} disabled={!customTheme} />
              <ColorField label="Panel base" value={custom.panel} onChange={(value) => setCustom((current) => ({ ...current, panel: value }))} disabled={!customTheme} />
              <div className="rounded-sm border border-outline-variant/50 bg-surface-lowest/50 p-2.5">
                <p className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">Preview tokens</p>
                <div className="mt-2 flex h-7 overflow-hidden rounded-sm border border-white/10">
                  {tokens.map((token) => (
                    <span key={token.label} className="flex-1" style={{ background: token.hex }} title={`${token.label} ${token.hex}`} />
                  ))}
                </div>
                <div className="mt-1.5 flex justify-between font-mono text-[8px] text-outline">
                  <span>{custom.accent}</span>
                  <span>{custom.gold}</span>
                </div>
              </div>
            </div>
            <div className="border-t border-outline-variant/40 px-4 py-3">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <p className="max-w-md text-[10.5px] leading-4 text-on-surface-variant/65">
                  Applying a theme refreshes Rainmeter immediately. Cursor and crosshair follow only when their auto-follow settings are enabled.
                </p>
                <Button variant="primary" size="sm" icon="check" loading={applying} onClick={applyTheme}>
                  Apply {selected}
                </Button>
              </div>
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader title="Applied composition" hint="Read from settings.json and the theme registry." icon="layers" />
            <div className="p-3">
              <div className="flex items-center gap-3">
                <ThemeOrb accent={previewAccent} />
                <div className="min-w-0 flex-1">
                  <p className="truncate font-display text-headline-md text-on-surface">{selected}</p>
                  <p className="truncate text-[10.5px] text-on-surface-variant/65">{selectedTheme?.description ?? "Custom palette"}</p>
                </div>
                <Badge tone={settings.theme === selected ? "cyan" : "muted"} dot={settings.theme === selected}>
                  {settings.theme === selected ? "Live" : "Edited"}
                </Badge>
              </div>
              <Divider className="my-3" />
              <dl className="space-y-2 text-[11px]">
                {[
                  { label: "Widget theme", value: settings.theme, icon: "widgets" },
                  { label: "Shell overlays", value: shell.running ? `${shell.theme}${shell.palette ? " · studio palette" : " · theme palette"}` : "Host not running", icon: "layers" },
                  { label: "Cursor preset", value: `${settings.cursor || "Default"} · ${settings.cursorShape}`, icon: "arrow_selector_tool" },
                  { label: "Crosshair", value: crosshair.running ? "Overlay running" : "Overlay idle", icon: "gps_fixed" },
                  { label: "Widgets enabled", value: `${enabledWidgets} of ${widgets.length}`, icon: "dashboard" },
                ].map((row) => (
                  <div key={row.label} className="flex items-center gap-2">
                    <Icon name={row.icon} size={13} className="text-outline" />
                    <dt className="flex-1 text-outline">{row.label}</dt>
                    <dd className="max-w-[160px] truncate text-right text-on-surface-variant">{row.value}</dd>
                  </div>
                ))}
              </dl>
              <Button variant="primary" className="mt-4 w-full" icon="palette" loading={applying} onClick={applyTheme}>
                Apply Theme
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Theme behavior" icon="auto_awesome" />
            <div className="divide-y divide-outline-variant/40 px-3">
              <ToggleRow
                title="Follow wallpaper palette"
                description="Extract a fresh palette when the wallpaper changes."
                checked={settings.autoTheme}
                onChange={(value) => updateSetting("autoTheme", value)}
              />
              <ToggleRow
                title="Sync Start + taskbar accent"
                description="Write the Windows accent color and colorization values."
                checked={settings.startAccent}
                onChange={(value) => updateSetting("startAccent", value)}
              />
              <ToggleRow
                title="Auto-tint cursor"
                description="Regenerate the Wallpaper cursor pack from the active palette."
                checked={settings.autoCursor}
                onChange={(value) => updateSetting("autoCursor", value)}
              />
              <ToggleRow
                title="Follow crosshair color"
                description="Update the running reticle whenever the theme changes."
                checked={settings.autoCrosshair}
                onChange={(value) => updateSetting("autoCrosshair", value)}
              />
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Preview layers" hint="Preview-only; does not change Windows." icon="visibility" />
            <div className="divide-y divide-outline-variant/40 px-3">
              <ToggleRow title="Taskbar" checked={previewLayers.taskbar} onChange={(value) => setPreviewLayers((current) => ({ ...current, taskbar: value }))} />
              <ToggleRow title="Widgets" checked={previewLayers.widgets} onChange={(value) => setPreviewLayers((current) => ({ ...current, widgets: value }))} />
              <ToggleRow title="Crosshair overlay" checked={previewLayers.crosshair} onChange={(value) => setPreviewLayers((current) => ({ ...current, crosshair: value }))} />
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Token sheet" icon="token" />
            <div className="space-y-2 p-3">
              {tokens.map((token) => (
                <div key={token.label} className="flex items-center gap-2">
                  <span className="h-4 w-7 rounded-sm border border-white/10" style={{ background: token.hex }} />
                  <span className="flex-1 text-[11px] text-on-surface-variant/80">{token.label}</span>
                  <span className="font-mono text-[10px] text-outline">{token.hex}</span>
                </div>
              ))}
              <div className="pt-1">
                <Field label="Accent contrast" hint="Cyan accents are tuned for dark obsidian surfaces.">
                  <div className="flex items-center gap-2">
                    <StatusDot tone="success" />
                    <span className="font-mono text-[10px] text-success">AA on surface-lowest</span>
                  </div>
                </Field>
              </div>
            </div>
          </Panel>
        </aside>
      </div>
    </PageContainer>
  );
}

function ThemeCard({ theme, active, onSelect }: { theme: ThemePreset; active: boolean; onSelect: () => void }) {
  return (
    <button
      type="button"
      onClick={onSelect}
      aria-pressed={active}
      className={cx(
        "focus-ring group relative overflow-hidden rounded-md border bg-surface-lowest/40 p-2.5 text-left transition duration-100",
        active ? "border-primary/70 shadow-glow" : "border-outline-variant/60 hover:border-primary/35 hover:bg-surface-high/30",
      )}
    >
      <div className="mb-2 flex h-6 overflow-hidden rounded-sm border border-white/10">
        {swatchOrder.map((entry) => (
          <span
            key={entry.key}
            className="flex-1"
            style={{ background: theme[entry.key] }}
          />
        ))}
      </div>
      <div className="flex items-start justify-between gap-1.5">
        <div className="min-w-0">
          <p className="truncate text-[11.5px] font-semibold text-on-surface">{theme.name}</p>
          <p className="truncate font-mono text-[8.5px] uppercase tracking-[0.06em] text-outline">{theme.cursor} cursor</p>
        </div>
        {active && <Icon name="check_circle" size={14} className="shrink-0 text-primary" filled />}
      </div>
      <p className="mt-1 line-clamp-2 text-[10px] leading-4 text-on-surface-variant/55">{theme.description}</p>
    </button>
  );
}

function ThemeOrb({ accent }: { accent: string }) {
  return (
    <span
      className="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-full border border-white/10"
      style={{ background: `radial-gradient(circle at 32% 30%, ${accent}, rgba(9,15,17,0.4) 68%), #101719` }}
    >
      <span className="h-4 w-4 rounded-full border border-white/25 bg-black/35" />
    </span>
  );
}
