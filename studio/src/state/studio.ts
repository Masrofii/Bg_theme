import { create } from "zustand";
import { callAction, StudioApiError } from "../lib/bridge";
import type { Bootstrap } from "../lib/types";
import { uid } from "../lib/utils";

export type ToastTone = "success" | "error" | "info";

export interface Toast {
  id: string;
  title: string;
  message?: string;
  tone: ToastTone;
}

interface ExecuteOptions {
  success?: string;
  refresh?: boolean;
  silent?: boolean;
}

interface StudioStore {
  phase: "loading" | "ready" | "error";
  refreshing: boolean;
  data: Bootstrap | null;
  error: string | null;
  errorDetail: string | null;
  toasts: Toast[];
  sidebarCollapsed: boolean;
  commandOpen: boolean;
  load: () => Promise<void>;
  refresh: () => Promise<void>;
  execute: <T = unknown>(action: string, payload?: unknown, options?: ExecuteOptions) => Promise<T | null>;
  toast: (title: string, tone?: ToastTone, message?: string) => void;
  dismissToast: (id: string) => void;
  setSidebarCollapsed: (collapsed: boolean) => void;
  setCommandOpen: (open: boolean) => void;
}

const storedCollapsed = (() => {
  try {
    return localStorage.getItem("teshii.sidebar") === "collapsed";
  } catch {
    return false;
  }
})();

export const useStudio = create<StudioStore>((set, get) => ({
  phase: "loading",
  refreshing: false,
  data: null,
  error: null,
  errorDetail: null,
  toasts: [],
  sidebarCollapsed: storedCollapsed,
  commandOpen: false,

  load: async () => {
    set({ phase: get().data ? "ready" : "loading", error: null, errorDetail: null });
    try {
      const data = await callAction<Bootstrap>("bootstrap");
      set({ data, phase: "ready", refreshing: false });
    } catch (error) {
      const apiError = error instanceof StudioApiError ? error : null;
      set({
        phase: "error",
        refreshing: false,
        error: apiError?.message ?? (error instanceof Error ? error.message : "The Studio backend is unavailable."),
        errorDetail: apiError?.detail ?? null,
      });
    }
  },

  refresh: async () => {
    if (get().refreshing) return;
    set({ refreshing: true });
    try {
      const data = await callAction<Bootstrap>("bootstrap");
      set({ data, phase: "ready", refreshing: false, error: null, errorDetail: null });
    } catch (error) {
      const apiError = error instanceof StudioApiError ? error : null;
      set({
        refreshing: false,
        error: apiError?.message ?? (error instanceof Error ? error.message : "Refresh failed."),
        errorDetail: apiError?.detail ?? null,
      });
      if (get().data) get().toast("Refresh failed", "error", apiError?.message);
    }
  },

  execute: async <T = unknown,>(action: string, payload: unknown = {}, options: ExecuteOptions = {}) => {
    const { success, refresh = true, silent = false } = options;
    try {
      const result = await callAction<T>(action, payload);
      if (success) get().toast(success, "success");
      if (refresh) {
        await get().refresh();
      }
      return result;
    } catch (error) {
      const apiError = error instanceof StudioApiError ? error : null;
      const message = apiError?.message ?? (error instanceof Error ? error.message : "Action failed.");
      if (!silent) get().toast(message, "error", apiError?.detail);
      return null;
    }
  },

  toast: (title, tone = "info", message) => {
    const entry: Toast = { id: uid("toast"), title, message, tone };
    set((state) => ({ toasts: [...state.toasts.slice(-3), entry] }));
  },

  dismissToast: (id) => set((state) => ({ toasts: state.toasts.filter((toast) => toast.id !== id) })),

  setSidebarCollapsed: (collapsed) => {
    try {
      localStorage.setItem("teshii.sidebar", collapsed ? "collapsed" : "expanded");
    } catch {
      /* localStorage can be unavailable in hardened webviews */
    }
    set({ sidebarCollapsed: collapsed });
  },

  setCommandOpen: (open) => set({ commandOpen: open }),
}));
