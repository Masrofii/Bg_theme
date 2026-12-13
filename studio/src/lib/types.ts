export interface Envelope<T> {
  ok: boolean;
  data?: T;
  error?: string;
  detail?: string;
  warnings?: string[];
  message?: string;
}

export interface AppliedWallpaper {
  id: string;
  title: string;
  kind: string;
  source: string;
  appliedAt: string;
}

export interface ToolState {
  installed: boolean;
  running: boolean;
  path: string | null;
  version?: string | null;
  detail?: string | null;
}

export interface SystemStatus {
  root: string;
  os: string;
  build: string;
  arch: string;
  admin: boolean;
  powershell: string;
  webview2: string | null;
  dotnet: string | null;
  resolution: string;
  gpu: string;
  dpi: number;
  rainmeter: ToolState;
  lively: ToolState;
  translucentTb: ToolState & { settingsPath: string | null; launchTarget: string | null; kind: string };
  ffmpeg: { available: boolean; path: string | null };
  storage: { libraryBytes: number; freeBytes: number; totalBytes: number };
  activeProfile: string | null;
  lastApplied: AppliedWallpaper | null;
  localWallpapers: number;
  cursorPacks: number;
  profiles: number;
  queueActive: number;
  backendVersion: string;
}

export type WallpaperKind = "video" | "photo" | "shader" | "html";
export type WallpaperOrigin = "local" | "sample" | "catalog";
export type WallpaperStatus = "ready" | "partial" | "downloading" | "not_downloaded" | "failed";

export interface WallpaperItem {
  id: string;
  title: string;
  kind: WallpaperKind;
  origin: WallpaperOrigin;
  source: string;
  thumb: string | null;
  width: number;
  height: number;
  duration: number;
  bytes: number;
  status: WallpaperStatus;
  accent: string | null;
  detail: string;
  applied: boolean;
  createdAt: string | null;
}

export interface ThemePreset {
  id: string;
  name: string;
  description: string;
  accent: string;
  gold: string;
  panel: string;
  text: string;
  dot: string;
  cursor: string;
  builtIn: boolean;
}

export interface CursorPack {
  id: string;
  name: string;
  shape: string;
  path: string;
  available: boolean;
  active: boolean;
  shapes: string[];
  bytes: number;
}

export interface WidgetItem {
  id: string;
  name: string;
  description: string;
  category: string;
  enabled: boolean;
  active: boolean;
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface WidgetSettings {
  style: string;
  corner: number;
  opacity: number;
  hideTags: boolean;
  hideAccent: boolean;
  fontUI: string;
  fontDisplay: string;
  clockFormat: string;
  dateFormat: string;
  systemDrive: string;
  dataDrive: string;
}

export interface CrosshairState {
  style: string;
  color: string;
  size: number;
  thickness: number;
  gap: number;
  opacity: number;
  outline: boolean;
  running: boolean;
  hotkeyToggle: string;
  hotkeyQuit: string;
  configPath: string;
  scriptAvailable: boolean;
}

export interface TaskbarState {
  installed: boolean;
  running: boolean;
  accent: string;
  color: string;
  settingsPath: string | null;
  launchTarget: string | null;
  kind: string;
  version: string | null;
  editable: boolean;
  detail: string;
}

export interface PinnedApp {
  name: string;
  target: string;
  args: string;
  kind: string;
  icon: string;
}

export interface StartState {
  accent: string;
  suggestionsEnabled: boolean;
  showRecent: boolean;
  layout: "grid" | "list";
  pinned: PinnedApp[];
  startScriptAvailable: boolean;
  recentApps: { name: string; target: string }[];
}

export interface ProfileSummary {
  id: string;
  name: string;
  createdAt: string;
  bytes: number;
  active: boolean;
  summary: string;
  wallpaper: string | null;
  accent: string;
}

export interface DownloadItem {
  id: string;
  title: string;
  status: WallpaperStatus;
  bytes: number;
  source: string;
  thumb: string | null;
  updatedAt: string;
  detail: string;
  logTail: string;
  canCancel: boolean;
  canBuild: boolean;
  outputPath: string | null;
  progress: number;
  phase: string;
  duration: number;
  track: string | null;
  character: string | null;
}

export interface Diagnostic {
  id: string;
  label: string;
  detail: string;
  status: "ready" | "warning" | "missing";
  version?: string | null;
}

export interface ActivityEntry {
  at: string;
  text: string;
  tone: "info" | "success" | "error";
}

export interface StudioSettings {
  theme: string;
  autoTheme: boolean;
  autoCursor: boolean;
  autoCrosshair: boolean;
  startAccent: boolean;
  cursor: string;
  cursorShape: string;
  customPalette: { red: string; gold: string; panel: string } | null;
}

export interface Bootstrap {
  status: SystemStatus;
  settings: StudioSettings;
  wallpapers: WallpaperItem[];
  themes: ThemePreset[];
  cursors: CursorPack[];
  widgets: WidgetItem[];
  widgetSettings: WidgetSettings;
  crosshair: CrosshairState;
  taskbar: TaskbarState;
  start: StartState;
  profiles: ProfileSummary[];
  downloads: DownloadItem[];
  diagnostics: Diagnostic[];
  activity: ActivityEntry[];
}

export interface ActionResult {
  message?: string;
  warnings?: string[];
  [key: string]: unknown;
}
