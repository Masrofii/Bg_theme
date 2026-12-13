import { useMemo, useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Divider } from "../components/ui/Surface";
import { Button } from "../components/ui/Button";
import { Badge, StatusDot, Kbd } from "../components/ui/Feedback";
import { ColorField, Slider, Toggle } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { DesktopPreview } from "../components/desktop/DesktopPreview";
import { cx } from "../lib/utils";
import type { CrosshairState } from "../lib/types";

const styles: { value: string; label: string; icon: string }[] = [
  { value: "Cross", label: "Cross", icon: "add" },
  { value: "Dot", label: "Dot", icon: "circle" },
  { value: "Circle", label: "Ring", icon: "radio_button_unchecked" },
  { value: "TShape", label: "T-Shape", icon: "vertical_align_top" },
];

const swatches = ["#22D3EE", "#F84F62", "#A855F7", "#22C55E", "#F59E0B", "#F5F5F5"];

function Reticle({
  style,
  color,
  size,
  thickness,
  gap,
  opacity,
  outline,
}: {
  style: string;
  color: string;
  size: number;
  thickness: number;
  gap: number;
  opacity: number;
  outline: boolean;
}) {
  const alpha = Math.max(0, Math.min(1, opacity / 100));
  const shadow = outline ? "0 0 0 1px rgba(0,0,0,0.8)" : undefined;
  const line = (extra: React.CSSProperties) => ({
    position: "absolute" as const,
    background: color,
    opacity: alpha,
    boxShadow: shadow,
    ...extra,
  });
  return (
    <div className="relative flex h-full w-full items-center justify-center" aria-hidden="true">
      {style === "Dot" && (
        <span
          className="rounded-full"
          style={{ width: thickness * 2.4, height: thickness * 2.4, background: color, opacity: alpha, boxShadow: shadow }}
        />
      )}
      {style === "Circle" && (
        <span
          className="rounded-full"
          style={{ width: size * 2.4, height: size * 2.4, border: `${thickness}px solid ${color}`, opacity: alpha, boxShadow: shadow }}
        />
      )}
      {style === "Cross" && (
        <>
          <span style={line({ width: thickness, height: size, top: `calc(50% - ${gap + size}px)`, left: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ width: thickness, height: size, top: `calc(50% + ${gap}px)`, left: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ height: thickness, width: size, left: `calc(50% - ${gap + size}px)`, top: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ height: thickness, width: size, left: `calc(50% + ${gap}px)`, top: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ width: thickness, height: thickness, left: `calc(50% - ${thickness / 2}px)`, top: `calc(50% - ${thickness / 2}px)` })} />
        </>
      )}
      {style === "TShape" && (
        <>
          <span style={line({ height: thickness, width: size * 2 + gap * 2, left: `calc(50% - ${size + gap}px)`, top: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ width: thickness, height: size, top: `calc(50% + ${gap}px)`, left: `calc(50% - ${thickness / 2}px)` })} />
        </>
      )}
    </div>
  );
}

export function CrosshairStudioPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const { crosshair, wallpapers, settings } = data;
  const [draft, setDraft] = useState<CrosshairState>(crosshair);
  const [saving, setSaving] = useState(false);
  const [toggling, setToggling] = useState(false);
  const activeWallpaper = wallpapers.find((item) => item.applied) ?? wallpapers[0] ?? null;

  const dirty = useMemo(
    () =>
      JSON.stringify({
        style: draft.style,
        color: draft.color,
        size: draft.size,
        thickness: draft.thickness,
        gap: draft.gap,
        opacity: draft.opacity,
        outline: draft.outline,
      }) !==
      JSON.stringify({
        style: crosshair.style,
        color: crosshair.color,
        size: crosshair.size,
        thickness: crosshair.thickness,
        gap: crosshair.gap,
        opacity: crosshair.opacity,
        outline: crosshair.outline,
      }),
    [draft, crosshair],
  );

  const patch = <K extends keyof CrosshairState>(key: K, value: CrosshairState[K]) =>
    setDraft((current) => ({ ...current, [key]: value }));

  const save = async (restartIfRunning = true) => {
    if (!/^#[0-9A-Fa-f]{6}$/.test(draft.color)) {
      toast("Pick a valid six-digit hex color", "error");
      return null;
    }
    setSaving(true);
    const result = await execute(
      "crosshair_save",
      {
        style: draft.style,
        color: draft.color,
        size: draft.size,
        thickness: draft.thickness,
        gap: draft.gap,
        opacity: draft.opacity,
        outline: draft.outline,
        restart: crosshair.running && restartIfRunning,
      },
      { success: "Crosshair configuration saved" },
    );
    setSaving(false);
    return result;
  };

  const toggleOverlay = async () => {
    if (!crosshair.scriptAvailable) {
      toast("Crosshair.ps1 is missing", "error", "Restore the overlay script in Documents\\Teshii to enable the reticle.");
      return;
    }
    setToggling(true);
    if (crosshair.running) {
      await execute("crosshair_stop", {}, { success: "Crosshair overlay stopped" });
    } else {
      await save(false);
      await execute("crosshair_start", {}, { success: "Crosshair overlay started" });
    }
    setToggling(false);
  };

  const reset = async () => {
    setSaving(true);
    await execute("crosshair_reset", {}, { success: "Crosshair restored to the Studio default" });
    setDraft((current) => ({ ...current, style: "Cross", color: "#22D3EE", size: 18, thickness: 2, gap: 6, opacity: 90, outline: true }));
    setSaving(false);
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={crosshair.running ? "success" : "muted"} pulse={crosshair.running} />
            {crosshair.running ? "Overlay active" : "Overlay stopped"} · {crosshair.hotkeyToggle} toggles
          </>
        }
        title="Crosshair Studio"
        description="Design a reticle that renders as a click-through Windows overlay. Changes are saved to crosshair.json and can restart the live overlay immediately."
        actions={
          <>
            <Button icon="settings_backup_restore" loading={saving} onClick={reset}>
              Reset
            </Button>
            <Button icon="save" loading={saving} disabled={!dirty} onClick={() => save()}>
              Save changes
            </Button>
            <Button
              variant="primary"
              icon={crosshair.running ? "stop_circle" : "play_circle"}
              loading={toggling}
              disabled={!crosshair.scriptAvailable}
              onClick={toggleOverlay}
            >
              {crosshair.running ? "Stop overlay" : "Start overlay"}
            </Button>
          </>
        }
      />

      {!crosshair.scriptAvailable && (
        <div className="mt-4 flex items-start gap-2.5 rounded-md border border-warning/30 bg-warning/[0.06] px-3.5 py-2.5">
          <Icon name="warning" size={17} className="mt-0.5 text-warning" />
          <div>
            <p className="text-title-sm text-tertiary">Crosshair.ps1 was not found</p>
            <p className="mt-0.5 text-[11px] text-on-surface-variant/70">
              The overlay cannot start. The editor still saves crosshair.json so the reticle is ready when the script is restored.
            </p>
          </div>
        </div>
      )}

      <div className="mt-4 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
        <div className="min-w-0 space-y-4">
          <Panel className="overflow-hidden">
            <PanelHeader
              title="Overlay preview"
              hint="The reticle is drawn at the center of the active desktop, exactly as the overlay renders it."
              icon="gps_fixed"
              action={<Badge tone={crosshair.running ? "success" : "cyan"} dot={crosshair.running}>{crosshair.running ? "Live overlay" : "Draft"}</Badge>}
            />
            <div className="relative">
              <DesktopPreview
                wallpaper={activeWallpaper}
                accent={draft.color}
                resolution={data.status.resolution}
                taskbar={{ enabled: true, style: "acrylic", alignment: "center", color: draft.color, showSearch: false, showWidgets: false }}
                widgets={{ enabled: false }}
                hud={false}
              />
              <div className="absolute inset-0 z-30">
                <Reticle {...draft} />
              </div>
              <div className="pointer-events-none absolute left-2.5 top-2.5 z-40 flex items-center gap-1.5 rounded-sm border border-white/10 bg-black/45 px-2 py-1 backdrop-blur-md">
                <span className="h-1 w-1 rounded-full" style={{ background: draft.color }} />
                <span className="font-mono text-[8px] uppercase tracking-[0.1em] text-white/65">
                  {draft.style} · {draft.size}px
                </span>
              </div>
            </div>
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <p className="font-mono text-[9px] text-outline">
                Toggle <Kbd>{crosshair.hotkeyToggle.split("+").join(" ")}</Kbd> · Quit <Kbd>{crosshair.hotkeyQuit.split("+").join(" ")}</Kbd>
              </p>
              <div className="flex items-center gap-2">
                <Button size="sm" icon="save" loading={saving} disabled={!dirty} onClick={() => save()}>
                  Save draft
                </Button>
                <Button
                  size="sm"
                  variant="primary"
                  icon={crosshair.running ? "stop_circle" : "play_circle"}
                  loading={toggling}
                  disabled={!crosshair.scriptAvailable}
                  onClick={toggleOverlay}
                >
                  {crosshair.running ? "Stop" : "Start"}
                </Button>
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Reticle shape" hint="Each style writes the same fields the overlay reads at startup." icon="category" />
            <div className="grid grid-cols-2 gap-2 p-3 sm:grid-cols-4">
              {styles.map((entry) => (
                <button
                  key={entry.value}
                  type="button"
                  onClick={() => patch("style", entry.value)}
                  aria-pressed={draft.style === entry.value}
                  className={cx(
                    "focus-ring rounded-md border p-2.5 text-left transition",
                    draft.style === entry.value
                      ? "border-primary/60 bg-primary/[0.06] shadow-glow"
                      : "border-outline-variant/60 bg-surface-lowest/40 hover:border-primary/30",
                  )}
                >
                  <span className="mb-2 flex h-12 items-center justify-center rounded-sm border border-white/10 bg-[radial-gradient(circle_at_50%_50%,#12262C_0%,#080D0F_100%)]">
                    <span className="flex h-9 w-9 items-center justify-center">
                      <Reticle
                        style={entry.value}
                        color={draft.color}
                        size={7}
                        thickness={1.4}
                        gap={3}
                        opacity={100}
                        outline={false}
                      />
                    </span>
                  </span>
                  <span className="flex items-center justify-between">
                    <span className="text-[11.5px] font-semibold text-on-surface">{entry.label}</span>
                    {draft.style === entry.value && <Icon name="check_circle" size={13} className="text-primary" filled />}
                  </span>
                </button>
              ))}
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Reticle geometry" hint="Values are pixels at 100% DPI; Windows scales the overlay with the display." icon="straighten" />
            <div className="grid gap-4 p-4 sm:grid-cols-2">
              <Slider label="Arm length" value={draft.size} min={2} max={48} onChange={(value) => patch("size", value)} format={(value) => `${value} px`} />
              <Slider label="Thickness" value={draft.thickness} min={1} max={10} onChange={(value) => patch("thickness", value)} format={(value) => `${value} px`} />
              <Slider label="Center gap" value={draft.gap} min={0} max={32} onChange={(value) => patch("gap", value)} format={(value) => `${value} px`} />
              <Slider label="Opacity" value={draft.opacity} min={10} max={100} onChange={(value) => patch("opacity", value)} format={(value) => `${value}%`} />
            </div>
            <Divider />
            <div className="grid gap-4 p-4 sm:grid-cols-2">
              <ColorField label="Reticle color" value={draft.color} onChange={(value) => patch("color", value)} />
              <div>
                <p className="label-caps mb-1.5 text-[9px]">Palette</p>
                <div className="flex flex-wrap gap-1.5">
                  {swatches.map((swatch) => (
                    <button
                      key={swatch}
                      type="button"
                      aria-label={`Use ${swatch}`}
                      onClick={() => patch("color", swatch)}
                      className={cx(
                        "h-6 w-6 rounded-sm border transition",
                        draft.color.toUpperCase() === swatch.toUpperCase() ? "border-white ring-1 ring-primary" : "border-white/15 hover:border-white/40",
                      )}
                      style={{ background: swatch }}
                    />
                  ))}
                </div>
              </div>
              <label className="flex items-center justify-between gap-3 rounded-sm border border-outline-variant/50 bg-surface-lowest/40 px-2.5 py-2 sm:col-span-2">
                <span>
                  <span className="block text-[11.5px] text-on-surface">Dark outline</span>
                  <span className="block text-[10px] text-outline">Adds a 1px dark edge so the reticle stays visible on bright scenes.</span>
                </span>
                <Toggle label="Dark outline" checked={draft.outline} onChange={(value) => patch("outline", value)} />
              </label>
            </div>
            <div className="flex items-center justify-between gap-2 border-t border-outline-variant/40 px-4 py-2.5">
              <p className="text-[10px] text-on-surface-variant/55">
                Applying while the overlay runs restarts it once and re-reads crosshair.json.
              </p>
              <Button size="sm" variant="primary" icon="check" loading={saving} disabled={!dirty} onClick={() => save()}>
                Apply to overlay
              </Button>
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader
              title="Overlay status"
              hint="Detected from crosshair.pid and the running PowerShell process."
              icon="sensors"
              action={<StatusDot tone={crosshair.running ? "success" : "muted"} pulse={crosshair.running} />}
            />
            <div className="space-y-2 p-3 text-[11px]">
              {[
                ["Process", crosshair.running ? "Running" : "Stopped"],
                ["Script", crosshair.scriptAvailable ? "Available" : "Missing"],
                ["Toggle hotkey", crosshair.hotkeyToggle],
                ["Quit hotkey", crosshair.hotkeyQuit],
                ["Config", "crosshair.json"],
              ].map(([label, value]) => (
                <div key={label} className="flex items-center justify-between gap-2 border-b border-outline-variant/30 pb-1.5 last:border-0 last:pb-0">
                  <span className="text-outline">{label}</span>
                  <span className="truncate text-right text-on-surface-variant">{value}</span>
                </div>
              ))}
              <div className="rounded-sm border border-outline-variant/40 bg-surface-lowest/40 p-2">
                <p className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">Config path</p>
                <p className="mt-0.5 break-all font-mono text-[8.5px] leading-4 text-on-surface-variant/60">{crosshair.configPath}</p>
              </div>
              <div className="grid grid-cols-2 gap-2 pt-1">
                <Button size="sm" icon="folder_open" onClick={() => execute("open_path", { path: crosshair.configPath }, { refresh: false })}>
                  Config
                </Button>
                <Button size="sm" icon="description" onClick={() => execute("open_path", { path: `${data.status.root}\\crosshair.log` }, { refresh: false })}>
                  Log
                </Button>
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Session behavior" hint="Configured in crosshair.json." icon="auto_awesome" />
            <div className="space-y-2 p-3">
              <div className="flex items-center justify-between rounded-sm border border-outline-variant/40 bg-surface-lowest/30 px-2.5 py-2">
                <div>
                  <p className="text-[11px] text-on-surface">Follow theme color</p>
                  <p className="text-[9.5px] text-outline">Theme studio updates the reticle when enabled.</p>
                </div>
                <Badge tone={settings.autoCrosshair ? "success" : "muted"} dot={settings.autoCrosshair}>
                  {settings.autoCrosshair ? "On" : "Off"}
                </Badge>
              </div>
              <div className="flex items-center justify-between rounded-sm border border-outline-variant/40 bg-surface-lowest/30 px-2.5 py-2">
                <div>
                  <p className="text-[11px] text-on-surface">Click-through</p>
                  <p className="text-[9.5px] text-outline">The overlay never captures mouse input.</p>
                </div>
                <Badge tone="cyan">Always</Badge>
              </div>
              <Button
                size="sm"
                variant="outline"
                icon="palette"
                className="w-full"
                onClick={() => execute("settings_update", { autoCrosshair: !settings.autoCrosshair }, { success: "Crosshair theme follow updated" })}
              >
                {settings.autoCrosshair ? "Disable" : "Enable"} theme follow
              </Button>
            </div>
          </Panel>

          <div className="rounded-md border border-outline-variant/50 bg-surface-low/40 p-3">
            <div className="flex items-start gap-2">
              <Icon name="info" size={14} className="mt-0.5 text-outline" />
              <p className="text-[10px] leading-4 text-on-surface-variant/60">
                The overlay is a separate PowerShell process. Stopping it here removes the pid file and ends only processes running Crosshair.ps1.
              </p>
            </div>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
