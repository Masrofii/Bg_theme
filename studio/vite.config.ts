import { defineConfig, type Plugin } from "vite";
import react from "@vitejs/plugin-react";
import { spawn } from "node:child_process";
import { createReadStream, existsSync, statSync } from "node:fs";
import { extname, isAbsolute, join, normalize, resolve } from "node:path";
import { homedir } from "node:os";
import type { IncomingMessage, ServerResponse } from "node:http";

const studioRoot = resolve(__dirname);
const apiScript = join(studioRoot, "backend", "Teshii.Api.ps1");
const teshiiRoot = process.env.TESHII_ROOT ?? join(homedir(), "Documents", "Teshii");

function allowedRoots(): string[] {
  return [
    resolve(teshiiRoot),
    resolve(join(homedir(), "Documents", "Rainmeter", "Skins")),
    resolve(join(homedir(), "AppData", "Local", "Lively Wallpaper")),
    resolve(join(studioRoot, "resources", "samples")),
  ];
}

function isAllowedFile(candidate: string): boolean {
  const full = resolve(candidate);
  return allowedRoots().some((root) => full.toLowerCase().startsWith(root.toLowerCase() + "\\") || full.toLowerCase() === root.toLowerCase()) && existsSync(full) && statSync(full).isFile();
}

function runPowerShell(action: string, payload: unknown): Promise<string> {
  return new Promise((resolvePromise, reject) => {
    const child = spawn(
      "powershell.exe",
      ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", apiScript, "-Action", action],
      { windowsHide: true, cwd: studioRoot },
    );
    let stdout = "";
    let stderr = "";
    const timer = setTimeout(() => {
      child.kill();
      reject(new Error(`PowerShell action "${action}" timed out`));
    }, 120_000);
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => (stdout += chunk));
    child.stderr.on("data", (chunk) => (stderr += chunk));
    child.on("error", (error) => {
      clearTimeout(timer);
      reject(error);
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      if (code !== 0 && !stdout.trim()) {
        reject(new Error(stderr.trim() || `PowerShell exited with code ${code}`));
        return;
      }
      resolvePromise(stdout);
    });
    child.stdin.end(JSON.stringify(payload ?? {}));
  });
}

function jsonResponse(res: ServerResponse, status: number, value: unknown): void {
  res.statusCode = status;
  res.setHeader("Content-Type", "application/json; charset=utf-8");
  res.setHeader("Cache-Control", "no-store");
  res.end(JSON.stringify(value));
}

const MIME: Record<string, string> = {
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".png": "image/png",
  ".webp": "image/webp",
  ".gif": "image/gif",
  ".mp4": "video/mp4",
  ".webm": "video/webm",
  ".mkv": "video/x-matroska",
  ".cur": "image/x-icon",
  ".ani": "application/octet-stream",
  ".json": "application/json",
  ".ini": "text/plain",
  ".txt": "text/plain; charset=utf-8",
  ".log": "text/plain; charset=utf-8",
};

function serveFile(req: IncomingMessage, res: ServerResponse, file: string): void {
  if (!isAllowedFile(file)) {
    jsonResponse(res, 403, { ok: false, error: "Path is outside the allowed Studio roots" });
    return;
  }
  const stats = statSync(file);
  const type = MIME[extname(file).toLowerCase()] ?? "application/octet-stream";
  res.setHeader("Content-Type", type);
  res.setHeader("Accept-Ranges", "bytes");
  res.setHeader("Cache-Control", "private, max-age=30");
  const range = req.headers.range;
  if (range) {
    const match = /^bytes=(\d*)-(\d*)$/.exec(range);
    if (match) {
      const start = match[1] ? Number(match[1]) : 0;
      const end = match[2] ? Math.min(Number(match[2]), stats.size - 1) : stats.size - 1;
      if (start <= end && start < stats.size) {
        res.statusCode = 206;
        res.setHeader("Content-Range", `bytes ${start}-${end}/${stats.size}`);
        res.setHeader("Content-Length", String(end - start + 1));
        createReadStream(file, { start, end }).pipe(res);
        return;
      }
    }
  }
  res.statusCode = 200;
  res.setHeader("Content-Length", String(stats.size));
  createReadStream(file).pipe(res);
}

function studioDevApi(): Plugin {
  return {
    name: "teshii-studio-dev-api",
    configureServer(server) {
      server.middlewares.use(async (req, res, next) => {
        const url = new URL(req.url ?? "/", "http://localhost");
        if (url.pathname === "/api/health") {
          jsonResponse(res, 200, { ok: true, mode: "dev", apiScript });
          return;
        }
        if (url.pathname === "/api/file") {
          const raw = url.searchParams.get("path");
          if (!raw) {
            jsonResponse(res, 400, { ok: false, error: "Missing path" });
            return;
          }
          serveFile(req, res, isAbsolute(raw) ? raw : normalize(join(teshiiRoot, raw)));
          return;
        }
        if (url.pathname === "/api/action" && req.method === "POST") {
          let body = "";
          req.setEncoding("utf8");
          req.on("data", (chunk) => (body += chunk));
          req.on("end", async () => {
            try {
              const parsed = body ? (JSON.parse(body) as { action?: string; payload?: unknown }) : {};
              if (!parsed.action || !/^[a-z0-9_]+$/.test(parsed.action)) {
                jsonResponse(res, 400, { ok: false, error: "Invalid action" });
                return;
              }
              const output = await runPowerShell(parsed.action, parsed.payload ?? {});
              const text = output.replace(/^\uFEFF/, "").trim();
              const first = text.indexOf("{");
              const last = text.lastIndexOf("}");
              if (first < 0 || last <= first) {
                jsonResponse(res, 500, { ok: false, error: "Backend returned no JSON", detail: text.slice(0, 2000) });
                return;
              }
              const envelope = JSON.parse(text.slice(first, last + 1));
              jsonResponse(res, envelope.ok ? 200 : 500, envelope);
            } catch (error) {
              jsonResponse(res, 500, { ok: false, error: error instanceof Error ? error.message : String(error) });
            }
          });
          return;
        }
        next();
      });
    },
  };
}

export default defineConfig({
  plugins: [react(), studioDevApi()],
  resolve: {
    alias: { "@": resolve(__dirname, "src") },
  },
  clearScreen: false,
  server: {
    port: 1420,
    strictPort: true,
    host: "127.0.0.1",
    watch: { ignored: ["**/src-tauri/**", "**/backend/**"] },
  },
  envPrefix: ["VITE_", "TAURI_"],
  build: {
    target: "chrome110",
    minify: "esbuild",
    sourcemap: false,
  },
});
