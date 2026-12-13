import { convertFileSrc } from "@tauri-apps/api/core";
import type { Envelope } from "./types";

export const isTauri = typeof window !== "undefined" && "__TAURI_INTERNALS__" in window;

export class StudioApiError extends Error {
  detail?: string;
  warnings?: string[];
  constructor(message: string, detail?: string, warnings?: string[]) {
    super(message);
    this.name = "StudioApiError";
    this.detail = detail;
    this.warnings = warnings;
  }
}

async function tauriInvoke(action: string, payload: unknown): Promise<Envelope<unknown>> {
  const { invoke } = await import("@tauri-apps/api/core");
  return invoke<Envelope<unknown>>("studio_action", { action, payload });
}

async function devInvoke(action: string, payload: unknown): Promise<Envelope<unknown>> {
  const response = await fetch("/api/action", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ action, payload }),
  });
  const text = await response.text();
  try {
    return JSON.parse(text) as Envelope<unknown>;
  } catch {
    throw new StudioApiError(
      response.ok ? "The local backend returned an unreadable response." : `The local backend failed (${response.status}).`,
      text.slice(0, 800),
    );
  }
}

export async function callAction<T = unknown>(action: string, payload: unknown = {}): Promise<T> {
  if (!isTauri && !window.location.protocol.startsWith("http")) {
    throw new StudioApiError("Studio is running outside the desktop shell and the dev API is unavailable.");
  }
  const envelope = isTauri ? await tauriInvoke(action, payload) : await devInvoke(action, payload);
  if (!envelope.ok) {
    throw new StudioApiError(envelope.error ?? "The requested action failed.", envelope.detail, envelope.warnings);
  }
  return envelope.data as T;
}

export function fileUrl(path: string | null | undefined): string | undefined {
  if (!path) return undefined;
  if (isTauri) return convertFileSrc(path);
  return `/api/file?path=${encodeURIComponent(path)}`;
}

export async function windowAction(action: "minimize" | "toggleMaximize" | "close" | "isMaximized"): Promise<boolean> {
  if (!isTauri) return false;
  const { getCurrentWindow } = await import("@tauri-apps/api/window");
  const win = getCurrentWindow();
  if (action === "minimize") {
    await win.minimize();
    return true;
  }
  if (action === "close") {
    await win.close();
    return true;
  }
  if (action === "toggleMaximize") {
    await win.toggleMaximize();
    return win.isMaximized();
  }
  return win.isMaximized();
}

export type ResizeEdge = "North" | "South" | "East" | "West" | "NorthEast" | "NorthWest" | "SouthEast" | "SouthWest";

export async function startResizeDrag(direction: ResizeEdge): Promise<void> {
  if (!isTauri) return;
  const { getCurrentWindow } = await import("@tauri-apps/api/window");
  await getCurrentWindow().startResizeDragging(direction);
}

export async function openExternal(url: string): Promise<void> {
  if (isTauri) {
    const { openUrl } = await import("@tauri-apps/plugin-opener");
    await openUrl(url);
    return;
  }
  window.open(url, "_blank", "noopener,noreferrer");
}

export async function pickFile(kind: "video" | "image" | "profile" | "app"): Promise<string | null> {  if (!isTauri) return null;
  const { open } = await import("@tauri-apps/plugin-dialog");
  const filters =
    kind === "video"
      ? [{ name: "Video", extensions: ["mp4", "webm", "mkv", "mov", "avi", "m4v"] }]
      : kind === "image"
        ? [{ name: "Image", extensions: ["jpg", "jpeg", "png", "webp", "bmp"] }]
        : kind === "app"
          ? [{ name: "Application", extensions: ["exe", "lnk", "bat", "cmd", "msc"] }]
          : [{ name: "Teshii profile", extensions: ["json", "tprofile"] }];
  const selected = await open({ multiple: false, directory: false, filters });
  return typeof selected === "string" ? selected : null;
}

export async function pickFolder(): Promise<string | null> {
  if (!isTauri) return null;
  const { open } = await import("@tauri-apps/plugin-dialog");
  const selected = await open({ multiple: false, directory: true });
  return typeof selected === "string" ? selected : null;
}

export async function saveProfileFile(contents: string, suggestedName: string): Promise<boolean> {
  if (isTauri) {
    const { save } = await import("@tauri-apps/plugin-dialog");
    const { writeTextFile } = await import("@tauri-apps/plugin-fs");
    const target = await save({
      defaultPath: suggestedName,
      filters: [{ name: "Teshii profile", extensions: ["tprofile", "json"] }],
    });
    if (!target) return false;
    await writeTextFile(target, contents);
    return true;
  }
  const blob = new Blob([contents], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = suggestedName;
  link.click();
  URL.revokeObjectURL(url);
  return true;
}

export async function copyText(text: string): Promise<boolean> {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    return false;
  }
}
