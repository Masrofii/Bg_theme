import { useEffect, useRef } from "react";
import { Navigate, Route, Routes, useLocation } from "react-router-dom";
import { useStudio } from "./state/studio";
import { TitleBar } from "./components/shell/TitleBar";
import { Sidebar } from "./components/shell/Sidebar";
import { WindowResizeEdges } from "./components/shell/WindowResizeEdges";
import { CommandPalette } from "./components/shell/CommandPalette";
import { ToastViewport } from "./components/ui/Toast";
import { Button } from "./components/ui/Button";
import { Icon } from "./components/ui/Icon";
import { LogoMark } from "./components/shell/LogoMark";
import { ErrorState, Skeleton } from "./components/ui/Surface";
import { PageTransition } from "./lib/hooks";
import { openExternal } from "./lib/bridge";
import { allRoutes } from "./components/shell/nav";
import { HomePage } from "./pages/HomePage";
import { DiscoverPage } from "./pages/DiscoverPage";
import { WallpaperLibraryPage } from "./pages/WallpaperLibraryPage";
import { ThemeStudioPage } from "./pages/ThemeStudioPage";
import { TaskbarStudioPage } from "./pages/TaskbarStudioPage";
import { StartMenuStudioPage } from "./pages/StartMenuStudioPage";
import { WidgetStudioPage } from "./pages/WidgetStudioPage";
import { CursorStudioPage } from "./pages/CursorStudioPage";
import { CrosshairStudioPage } from "./pages/CrosshairStudioPage";
import { MarketplacePage } from "./pages/MarketplacePage";
import { ProfilesPage } from "./pages/ProfilesPage";
import { DownloadsPage } from "./pages/DownloadsPage";
import { SettingsPage } from "./pages/SettingsPage";
import { SetupWizardPage } from "./pages/SetupWizardPage";

function BootScreen() {
  return (
    <div className="flex min-h-full items-center justify-center p-8">
      <div className="w-full max-w-md text-center">
        <div className="mx-auto mb-5 flex h-12 w-12 animate-pulse-soft items-center justify-center rounded-lg border border-primary/20 bg-primary/5">
          <LogoMark size={26} />
        </div>
        <h1 className="font-display text-headline-lg text-on-surface">Reading your desktop</h1>
        <p className="mt-1 text-body-md text-on-surface-variant/75">Scanning wallpapers, cursor packs, widgets, and Windows capabilities.</p>
        <div className="mt-6 space-y-2">
          <Skeleton className="h-2 w-40 mx-auto" />
          <Skeleton className="h-16 w-full" />
        </div>
      </div>
    </div>
  );
}

function BackendError() {
  const error = useStudio((state) => state.error);
  const detail = useStudio((state) => state.errorDetail);
  const load = useStudio((state) => state.load);
  return (
    <div className="mx-auto flex min-h-full max-w-xl flex-col justify-center p-8">
      <ErrorState
        title="The local Studio engine did not answer"
        message={error ?? "The PowerShell bridge could not be reached."}
        detail={detail}
        action={
          <div className="flex gap-2">
            <Button variant="primary" icon="refresh" onClick={() => load()}>
              Retry connection
            </Button>
            <Button icon="folder_open" onClick={() => void openExternal("https://github.com/Masrofii/Bg_theme")}>
              Project repository
            </Button>
          </div>
        }
      />
      <div className="mt-4 rounded-md border border-outline-variant/60 bg-surface-low p-4 text-[11px] leading-5 text-on-surface-variant/80">
        {import.meta.env.DEV ? (
          <>
            <p className="mb-1 font-semibold text-on-surface">Starting the development shell</p>
            <p>
              Run <code className="rounded-sm bg-surface-high px-1 font-mono text-[10.5px] text-primary">npm run dev</code> inside{" "}
              <code className="rounded-sm bg-surface-high px-1 font-mono text-[10.5px]">Documents\Teshii\studio</code>. The Vite middleware starts the
              same PowerShell API used by the packaged Tauri app.
            </p>
          </>
        ) : (
          <>
            <p className="mb-1 font-semibold text-on-surface">Packaged engine</p>
            <p>
              The desktop app runs the bundled <code className="rounded-sm bg-surface-high px-1 font-mono text-[10.5px]">resources\backend\Teshii.Api.ps1</code>{" "}
              engine. If this persists, reinstall Teshii Studio so the backend and sample scene files are restored, then retry.
            </p>
          </>
        )}
      </div>
    </div>
  );
}

function Shell() {
  const location = useLocation();
  const phase = useStudio((state) => state.phase);
  const data = useStudio((state) => state.data);
  const refreshing = useStudio((state) => state.refreshing);
  const collapsed = useStudio((state) => state.sidebarCollapsed);
  const setCollapsed = useStudio((state) => state.setSidebarCollapsed);
  const setCommandOpen = useStudio((state) => state.setCommandOpen);
  const mainRef = useRef<HTMLElement>(null);

  useEffect(() => {
    document.documentElement.dataset.studioTheme = data?.settings.appearance ?? "obsidian";
  }, [data?.settings.appearance]);

  useEffect(() => {
    mainRef.current?.scrollTo({ top: 0 });
    const route = allRoutes.find((item) => item.to === location.pathname);
    document.title = `${route?.label ?? "Studio"} · Teshii Studio`;
  }, [location.pathname]);

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === "k") {
        event.preventDefault();
        setCommandOpen(true);
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [setCommandOpen]);

  return (
    <div className="flex h-full min-h-0 flex-col bg-surface-lowest">
      <a
        href="#studio-main"
        className="sr-only focus:not-sr-only focus:absolute focus:left-2 focus:top-10 focus:z-[120] focus:rounded focus:bg-primary focus:px-3 focus:py-1.5 focus:text-[12px] focus:font-semibold focus:text-[#002129]"
      >
        Skip to content
      </a>
      <TitleBar sidebarCollapsed={collapsed} />
      <div className="relative flex min-h-0 flex-1">
        <Sidebar collapsed={collapsed} onToggle={() => setCollapsed(!collapsed)} />
        <main
          id="studio-main"
          ref={mainRef}
          tabIndex={-1}
          className="scroll-area relative min-w-0 flex-1 bg-surface-lowest outline-none"
        >
          {refreshing && (
            <div className="pointer-events-none sticky top-0 z-30 h-px w-full overflow-hidden bg-primary/10">
              <div className="h-px w-1/3 animate-[shimmer_1.2s_linear_infinite] bg-gradient-to-r from-transparent via-primary to-transparent" />
            </div>
          )}
          {phase === "error" && !data ? (
            <BackendError />
          ) : !data ? (
            <BootScreen />
          ) : (
            <PageTransition routeKey={location.pathname}>
              <Routes>
                <Route path="/" element={<HomePage />} />
                <Route path="/discover" element={<DiscoverPage />} />
                <Route path="/wallpapers" element={<WallpaperLibraryPage />} />
                <Route path="/theme" element={<ThemeStudioPage />} />
                <Route path="/taskbar" element={<TaskbarStudioPage />} />
                <Route path="/start" element={<StartMenuStudioPage />} />
                <Route path="/widgets" element={<WidgetStudioPage />} />
                <Route path="/cursor" element={<CursorStudioPage />} />
                <Route path="/crosshair" element={<CrosshairStudioPage />} />
                <Route path="/marketplace" element={<MarketplacePage />} />
                <Route path="/profiles" element={<ProfilesPage />} />
                <Route path="/downloads" element={<DownloadsPage />} />
                <Route path="/settings" element={<SettingsPage />} />
                <Route path="/setup" element={<SetupWizardPage />} />
                <Route path="*" element={<Navigate to="/" replace />} />
              </Routes>
            </PageTransition>
          )}
        </main>
      </div>
      <CommandPalette />
      <ToastViewport />
      <WindowResizeEdges />
    </div>
  );
}

export default function App() {
  const load = useStudio((state) => state.load);
  useEffect(() => {
    load();
  }, [load]);
  return <Shell />;
}

export function PageContainer({ children, className = "" }: { children: React.ReactNode; className?: string }) {
  return <div className={`mx-auto w-full max-w-[1440px] px-5 py-5 ${className}`}>{children}</div>;
}

export function InlineNote({ icon = "info", children }: { icon?: string; children: React.ReactNode }) {
  return (
    <div className="flex items-start gap-2 rounded-sm border border-outline-variant/50 bg-surface-low/60 px-3 py-2 text-[11px] leading-[17px] text-on-surface-variant/75">
      <Icon name={icon} size={14} className="mt-0.5 shrink-0 text-outline" />
      <p>{children}</p>
    </div>
  );
}
