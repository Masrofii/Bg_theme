import { useState } from "react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, EmptyState, Field, Divider } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { TextInput, Toggle } from "../components/ui/Controls";
import { Modal } from "../components/ui/Modal";
import { Icon } from "../components/ui/Icon";
import { fileUrl, isTauri, pickFile, saveProfileFile } from "../lib/bridge";
import { formatBytes, formatDate, formatRelative, cx } from "../lib/utils";
import type { ProfileSummary } from "../lib/types";

const captureOptions = [
  { key: "wallpaper", label: "Active wallpaper", detail: "Remembers the applied scene and re-applies it on restore." },
  { key: "theme", label: "Theme + widgets", detail: "Palette, widget style, enabled Rainmeter skins, and geometry." },
  { key: "start", label: "Start pins + taskbar", detail: "Pinned app order, Start preferences, and taskbar settings file." },
  { key: "crosshair", label: "Crosshair + cursor", detail: "Reticle configuration and the selected cursor pack." },
] as const;

export function ProfilesPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const refresh = useStudio((state) => state.refresh);
  const toast = useStudio((state) => state.toast);
  const [captureOpen, setCaptureOpen] = useState(false);
  const [name, setName] = useState("");
  const [include, setInclude] = useState<Record<string, boolean>>({ wallpaper: true, theme: true, start: true, crosshair: true });
  const [busy, setBusy] = useState<string | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<ProfileSummary | null>(null);

  const profiles = data.profiles;
  const active = profiles.find((profile) => profile.active);

  const capture = async () => {
    const trimmed = name.trim();
    if (!trimmed) {
      toast("Give the profile a name", "error");
      return;
    }
    if (trimmed.length > 48) {
      toast("Profile names are limited to 48 characters", "error");
      return;
    }
    setBusy("capture");
    const result = await execute(
      "profile_capture",
      {
        name: trimmed,
        wallpaper: include.wallpaper,
        theme: include.theme,
        start: include.start,
        crosshair: include.crosshair,
      },
      { success: `Profile captured: ${trimmed}` },
    );
    setBusy(null);
    if (result) {
      setCaptureOpen(false);
      setName("");
    }
  };

  const apply = async (profile: ProfileSummary) => {
    setBusy(`apply-${profile.id}`);
    await execute("profile_apply", { id: profile.id }, { success: `Profile restored: ${profile.name}` });
    setBusy(null);
  };

  const remove = async () => {
    if (!deleteTarget) return;
    setBusy(`delete-${deleteTarget.id}`);
    await execute("profile_delete", { id: deleteTarget.id }, { success: `Deleted ${deleteTarget.name}` });
    setBusy(null);
    setDeleteTarget(null);
  };

  const exportProfile = async (profile: ProfileSummary) => {
    setBusy(`export-${profile.id}`);
    const result = await execute<{ contents: string; fileName: string }>("profile_export", { id: profile.id }, { refresh: false });
    setBusy(null);
    if (!result) return;
    const saved = await saveProfileFile(result.contents, result.fileName);
    if (saved) toast("Profile exported", "success", result.fileName);
  };

  const importProfile = async () => {
    if (!isTauri) {
      toast("Profile import needs the desktop app", "info", "Use Export in the browser and place the file in Documents\\Teshii\\Profiles.");
      return;
    }
    const path = await pickFile("profile");
    if (!path) return;
    await execute("profile_import", { path }, { success: "Profile imported" });
  };

  const reveal = (profile: ProfileSummary) => {
    execute("open_path", { path: `${data.status.root}\\Profiles\\${profile.id}.json` }, { refresh: false });
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={active ? "success" : "muted"} pulse={Boolean(active)} />
            {active ? `${active.name} is active` : "No profile applied yet"} · {profiles.length} snapshots
          </>
        }
        title="Profiles"
        description="Capture the complete desktop composition as one restorable snapshot. Profiles are plain JSON files that stay inside your Teshii folder."
        actions={
          <>
            <Button icon="upload_file" onClick={importProfile}>Import</Button>
            <Button icon="refresh" onClick={() => refresh()}>Rescan</Button>
            <Button variant="primary" icon="add" onClick={() => { setName(`Profile ${profiles.length + 1}`); setCaptureOpen(true); }}>
              Capture profile
            </Button>
          </>
        }
      />

      {profiles.length === 0 ? (
        <div className="mt-5 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
          <Panel>
            <EmptyState
              icon="layers"
              title="No desktop profiles yet"
              description="A profile records the active wallpaper, palette, widget layout, Start pins, taskbar settings, cursor, and crosshair. Capture your current setup as the first snapshot."
              action={
                <Button variant="primary" icon="add" onClick={() => { setName("My desktop"); setCaptureOpen(true); }}>
                  Capture the current desktop
                </Button>
              }
            />
          </Panel>
          <ProfileExplainer />
        </div>
      ) : (
        <div className="mt-5 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
          <div className="min-w-0">
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              {profiles.map((profile) => (
                <article
                  key={profile.id}
                  className={cx(
                    "group overflow-hidden rounded-md border bg-surface-low/70 transition",
                    profile.active ? "border-primary/55 shadow-glow" : "border-outline-variant/60 hover:border-primary/35",
                  )}
                >
                  <div className="relative h-[92px] overflow-hidden border-b border-outline-variant/40">
                    {profile.wallpaper ? (
                      <img src={fileUrl(profile.wallpaper)} alt="" className="h-full w-full object-cover transition duration-180 group-hover:scale-[1.03]" />
                    ) : (
                      <div className="h-full w-full" style={{ background: `radial-gradient(120% 140% at 20% 10%, ${profile.accent}44 0%, #0B1113 62%)` }} />
                    )}
                    <div className="absolute inset-0 bg-gradient-to-t from-black/80 via-black/10 to-transparent" />
                    <div className="absolute left-2 top-2 flex gap-1.5">
                      {profile.active && <Badge tone="cyan" dot>Active</Badge>}
                      <Badge tone="muted" className="border-white/10 bg-black/40 text-white/65 backdrop-blur-sm">{formatBytes(profile.bytes)}</Badge>
                    </div>
                    <div className="absolute bottom-2 left-2.5 right-2.5 flex items-end justify-between gap-2">
                      <div className="min-w-0">
                        <h3 className="truncate font-display text-headline-md text-white">{profile.name}</h3>
                        <p className="truncate font-mono text-[8px] uppercase tracking-[0.1em] text-white/55">{formatRelative(profile.createdAt)}</p>
                      </div>
                      <span className="h-4 w-8 shrink-0 rounded-sm border border-white/15" style={{ background: profile.accent }} />
                    </div>
                  </div>
                  <div className="p-3">
                    <p className="line-clamp-2 min-h-[32px] text-[10.5px] leading-4 text-on-surface-variant/65">{profile.summary}</p>
                    <div className="mt-2 flex items-center justify-between">
                      <p className="font-mono text-[9px] text-outline">{formatDate(profile.createdAt)}</p>
                      <div className="flex items-center gap-1">
                        <Button variant="ghost" size="sm" icon="ios_share" loading={busy === `export-${profile.id}`} onClick={() => exportProfile(profile)}>
                          Export
                        </Button>
                        <IconButton icon="folder_open" label={`Reveal ${profile.name}`} size={14} onClick={() => reveal(profile)} />
                        <IconButton icon="delete" label={`Delete ${profile.name}`} size={14} onClick={() => setDeleteTarget(profile)} />
                        <Button
                          size="sm"
                          variant={profile.active ? "outline" : "primary"}
                          icon={profile.active ? "check" : "restore"}
                          loading={busy === `apply-${profile.id}`}
                          onClick={() => apply(profile)}
                        >
                          {profile.active ? "Re-apply" : "Restore"}
                        </Button>
                      </div>
                    </div>
                  </div>
                </article>
              ))}
            </div>

            <Panel className="mt-3">
              <PanelHeader
                title="Recent restore behavior"
                hint="Applied from the same local engine used by every studio."
                icon="history"
              />
              <div className="divide-y divide-outline-variant/30">
                {[
                  { icon: "wallpaper", label: "Wallpaper", copy: "Photos apply through SystemParametersInfo; video loops verify in Lively." },
                  { icon: "palette", label: "Palette + widgets", copy: "Palette.inc and Options.inc are rewritten, then Rainmeter refreshes." },
                  { icon: "grid_view", label: "Start pins", copy: "pinned.json is replaced atomically and Explorer can be notified." },
                  { icon: "gps_fixed", label: "Crosshair", copy: "crosshair.json is written; a running overlay restarts once." },
                ].map((row) => (
                  <div key={row.label} className="flex items-center gap-2.5 px-3 py-2">
                    <span className="flex h-6 w-6 shrink-0 items-center justify-center rounded-sm border border-outline-variant/50 bg-surface-high/60 text-primary/80">
                      <Icon name={row.icon} size={13} />
                    </span>
                    <div className="min-w-0 flex-1">
                      <p className="text-[11px] text-on-surface">{row.label}</p>
                      <p className="truncate text-[10px] text-on-surface-variant/55">{row.copy}</p>
                    </div>
                    <Icon name="check" size={13} className="text-success" />
                  </div>
                ))}
              </div>
            </Panel>
          </div>

          <aside className="space-y-3">
            <Panel>
              <PanelHeader title="Active profile" hint="Written to the local profile index." icon="layers" />
              <div className="p-3">
                {active ? (
                  <>
                    <div className="flex items-center gap-2.5">
                      <span className="h-9 w-12 shrink-0 rounded-sm border border-white/10" style={{ background: active.accent }} />
                      <div className="min-w-0 flex-1">
                        <p className="truncate text-title-sm text-on-surface">{active.name}</p>
                        <p className="font-mono text-[9px] text-outline">restored {formatRelative(active.createdAt)}</p>
                      </div>
                      <Badge tone="cyan" dot>Live</Badge>
                    </div>
                    <Divider className="my-3" />
                    <p className="text-[10.5px] leading-4 text-on-surface-variant/65">{active.summary}</p>
                    <Button size="sm" variant="outline" icon="restore" className="mt-3 w-full" loading={busy === `apply-${active.id}`} onClick={() => apply(active)}>
                      Restore again
                    </Button>
                  </>
                ) : (
                  <p className="py-3 text-center text-[11px] text-on-surface-variant/60">
                    Apply a profile to pin its wallpaper, palette, and widget layout as the active composition.
                  </p>
                )}
              </div>
            </Panel>
            <ProfileExplainer />
            <div className="rounded-md border border-outline-variant/50 bg-surface-low/40 p-3">
              <div className="flex items-start gap-2">
                <Icon name="shield" size={14} className="mt-0.5 text-outline" />
                <p className="text-[10px] leading-4 text-on-surface-variant/60">
                  Profiles never include credentials or telemetry. They reference local files and can be copied to another machine that has the same
                  wallpapers and skins.
                </p>
              </div>
            </div>
          </aside>
        </div>
      )}

      <Modal
        open={captureOpen}
        onClose={() => setCaptureOpen(false)}
        title="Capture a desktop profile"
        description="Studio reads the active state and writes one snapshot. Nothing is uploaded."
        icon="add_a_photo"
        footer={
          <>
            <Button onClick={() => setCaptureOpen(false)}>Cancel</Button>
            <Button variant="primary" icon="save" loading={busy === "capture"} onClick={capture}>
              Capture profile
            </Button>
          </>
        }
      >
        <div className="space-y-4">
          <Field label="Profile name" hint="Shown in the profile grid and written alongside the snapshot.">
            <TextInput autoFocus value={name} maxLength={48} onChange={(event) => setName(event.target.value)} placeholder="e.g. Night city focus" />
          </Field>
          <div>
            <p className="label-caps mb-2 text-[9px]">Include</p>
            <div className="divide-y divide-outline-variant/40 rounded-sm border border-outline-variant/60">
              {captureOptions.map((option) => (
                <label key={option.key} className="flex items-start justify-between gap-3 px-3 py-2.5">
                  <span className="min-w-0">
                    <span className="block text-[11.5px] font-medium text-on-surface">{option.label}</span>
                    <span className="block text-[10px] leading-4 text-on-surface-variant/60">{option.detail}</span>
                  </span>
                  <Toggle
                    label={option.label}
                    checked={include[option.key]}
                    onChange={(value) => setInclude((current) => ({ ...current, [option.key]: value }))}
                  />
                </label>
              ))}
            </div>
          </div>
          <div className="flex items-start gap-2 rounded-sm border border-outline-variant/50 bg-surface-lowest/40 p-2.5">
            <Icon name="info" size={13} className="mt-0.5 text-outline" />
            <p className="text-[10px] leading-4 text-on-surface-variant/60">
              The snapshot stores file paths, palette values, widget geometry, Start pins, and crosshair geometry. Existing files on disk are not
              duplicated.
            </p>
          </div>
        </div>
      </Modal>

      <Modal
        open={Boolean(deleteTarget)}
        onClose={() => setDeleteTarget(null)}
        title="Delete this profile?"
        description={deleteTarget ? `${deleteTarget.name} will be removed from the local profile index.` : undefined}
        icon="delete"
        size="sm"
        footer={
          <>
            <Button onClick={() => setDeleteTarget(null)}>Keep profile</Button>
            <Button variant="danger" icon="delete" loading={busy === `delete-${deleteTarget?.id}`} onClick={remove}>
              Delete profile
            </Button>
          </>
        }
      >
        <p className="text-body-sm text-on-surface-variant/75">
          The snapshot file is deleted. Wallpapers, cursor packs, and skins that the profile referenced remain untouched.
        </p>
      </Modal>
    </PageContainer>
  );
}

function ProfileExplainer() {
  return (
    <Panel>
      <PanelHeader title="What gets captured" hint="One JSON snapshot per profile." icon="fact_check" />
      <div className="space-y-2.5 p-3.5">
        {[
          { icon: "wallpaper", title: "Wallpaper state", copy: "Applied scene id, source path, and palette source." },
          { icon: "palette", title: "Palette + widgets", copy: "Theme key, custom colors, widget style, and WindowX/Y." },
          { icon: "grid_view", title: "Start + taskbar", copy: "Pinned app order, Start toggles, and TranslucentTB values." },
          { icon: "gps_fixed", title: "Cursor + crosshair", copy: "Cursor pack selection, shape, and full reticle geometry." },
        ].map((row) => (
          <div key={row.title} className="flex gap-2.5">
            <span className="mt-0.5 flex h-6 w-6 shrink-0 items-center justify-center rounded-sm border border-outline-variant/50 bg-surface-high text-primary/80">
              <Icon name={row.icon} size={13} />
            </span>
            <div className="min-w-0">
              <p className="text-[11px] font-medium text-on-surface">{row.title}</p>
              <p className="text-[10px] leading-4 text-on-surface-variant/55">{row.copy}</p>
            </div>
          </div>
        ))}
      </div>
    </Panel>
  );
}
