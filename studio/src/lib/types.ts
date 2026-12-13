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
  previewPath: string | null;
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
  runtime?: "native" | "rainmeter";
  warning?: string | null;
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

export interface TaskbarContextState {
  label: string;
  changes: boolean;
  accent: string;
  color: string;
  alpha: number;
  rawColor: string;
  enabled: boolean;
  showPeek: boolean;
  showLine: boolean;
  blurRadius: number;
}

export interface TaskbarAlignmentInfo {
  supported: boolean;
  alignment: "left" | "center";
  raw: number | null;
  source: string;
  build: number;
  reason: string | null;
  settingsUri: string;
}

export interface TaskbarState {
  installed: boolean;
  running: boolean;
  accent: string;
  color: string;
  alpha?: number;
  contexts?: Record<string, TaskbarContextState>;
  alignment?: "left" | "center";
  alignmentInfo?: TaskbarAlignmentInfo;
  capabilities?: {
    win11: boolean;
    nativeAlignment: boolean;
    materials: string[];
    customDock: boolean;
    settingsUri: string;
  };
  journal?: {
    exists: boolean;
    path: string;
    createdAt: string | null;
    originalAlignment: number | null;
    originalSettings: string | null;
  };
  settingsPath: string | null;
  launchTarget: string | null;
  kind: string;
  version: string | null;
  editable: boolean;
  detail: string;
}

export interface ShellModuleState {
  label: string;
  enabled: boolean;
  visible: boolean;
  widgetId?: string;
  position?: string;
}

export interface ShellPreset {
  id: string;
  name: string;
  description: string;
  theme: string;
  dock?: Record<string, unknown>;
  topBar?: Record<string, unknown>;
  launchpad?: Record<string, unknown>;
}

export interface ShellStartPin {
  id: string;
  name: string;
  target: string;
  kind: string;
  iconPath?: string | null;
}

export interface ShellStartState {
  enabled: boolean;
  visible: boolean;
  layout: "grid" | "list" | "compact";
  showPins: boolean;
  showAllApps: boolean;
  showSearch: boolean;
  showClock: boolean;
  showLabels: boolean;
  width: number;
  height: number;
  iconSize: number;
  opacity: number;
  corner: number;
  hotkey?: string;
  hotkeyRegistered?: boolean;
  pins: ShellStartPin[];
}

export interface ShellDockState {
  enabled: boolean;
  layout: "dock" | "taskbar";
  position: "bottom" | "top" | "left" | "right";
  iconSize: number;
  gap: number;
  opacity: number;
  corner: number;
  magnify: boolean;
  showLabels: boolean;
  showClock: boolean;
  reserveSpace: boolean;
  autoHide: boolean;
  showRunning: boolean;
  pinCount: number;
}

export interface ShellTopBarState {
  enabled: boolean;
  visible: boolean;
  height: number;
  opacity: number;
  reserveSpace: boolean;
  showClock: boolean;
}

export interface ShellState {
  available: boolean;
  running: boolean;
  pid: number | null;
  exe: string | null;
  configPath: string;
  detail: string;
  theme: string;
  palette?: ShellPaletteOverride | null;
  shellMode?: "native" | "enhanced" | "custom";
  hideNativeTaskbar?: boolean;
  nativeTaskbar?: ShellNativeTaskbar | null;
  dockLayout?: "dock" | "taskbar";
  dockReserveSpace?: boolean;
  dock?: ShellDockState;
  topBar?: ShellTopBarState;
  start?: ShellStartState;
  themes: string[];
  presets: ShellPreset[];
  autostart: { enabled: boolean; path: string; target: string | null };
  modules: Record<string, ShellModuleState>;
  visibility?: Record<string, boolean>;
  media?: Record<string, unknown> | null;
  spectrumState?: Record<string, unknown> | null;
}

export interface ShellPaletteOverride {
  surface?: string | null;
  surfaceStrong?: string | null;
  text?: string | null;
  muted?: string | null;
  accent?: string | null;
  accent2?: string | null;
  border?: string | null;
  shadow?: string | null;
  isLight?: boolean | null;
}

export interface ShellNativeTaskbar {
  taskbarFound: boolean;
  state: number;
  autoHide: boolean;
  alwaysOnTop: boolean;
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

export type StudioAppearance = "obsidian" | "cupertino-light" | "cupertino-dark" | "liquid-glass" | "graphite";

export interface StudioSettings {
  theme: string;
  appearance: StudioAppearance;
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
  shell: ShellState;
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
