#!/usr/bin/env node
// Backs up the complete Stitch DESIGN_V2 project workspace (files + canvas metadata).
// Uses the v2 MCP endpoint's file_list/file_get tools.
import { mkdir, writeFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const API_KEY = process.env.STITCH_API_KEY;
const ENDPOINT = "https://stitch.googleapis.com/mcp/v2";
if (!API_KEY) { console.error("STITCH_API_KEY missing"); process.exit(1); }

const here = dirname(fileURLToPath(import.meta.url));
const outRoot = join(here, "backup", "vfs");
const projectId = process.argv[2] ?? "4841267129774520419";

class Client {
  constructor() { this.sessionId = null; this.nextId = 1; }
  headers() {
    const h = { "Content-Type": "application/json", Accept: "application/json, text/event-stream", "X-Goog-Api-Key": API_KEY };
    if (this.sessionId) h["Mcp-Session-Id"] = this.sessionId;
    return h;
  }
  async post(payload) {
    const res = await fetch(ENDPOINT, { method: "POST", headers: this.headers(), body: JSON.stringify(payload) });
    const sid = res.headers.get("mcp-session-id"); if (sid) this.sessionId = sid;
    const text = await res.text();
    if (!res.ok) throw new Error(`HTTP ${res.status}: ${text.slice(0, 400)}`);
    const msgs = parseMessages(text);
    if (payload.id === undefined) return null;
    const msg = msgs.find(m => m.id === payload.id) ?? msgs.at(-1);
    if (!msg) throw new Error(`no response: ${text.slice(0, 400)}`);
    if (msg.error) throw new Error(JSON.stringify(msg.error).slice(0, 800));
    return msg.result;
  }
  async init() {
    const r = await this.post({ jsonrpc: "2.0", id: this.nextId++, method: "initialize", params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "teshii-vfs-backup", version: "1.0.0" } } });
    await this.post({ jsonrpc: "2.0", method: "notifications/initialized" });
    return r;
  }
  async call(name, args) {
    const r = await this.post({ jsonrpc: "2.0", id: this.nextId++, method: "tools/call", params: { name, arguments: args } });
    if (r?.isError) throw new Error((r.content ?? []).map(c => c.text).join("\n").slice(0, 800));
    const text = (r?.content ?? []).find(c => c.type === "text")?.text;
    try { return text ? JSON.parse(text) : r; } catch { return text ?? r; }
  }
}

function parseMessages(body) {
  const t = body.trim();
  if (t.startsWith("{") || t.startsWith("[")) { const p = JSON.parse(t); return Array.isArray(p) ? p : [p]; }
  const out = [];
  for (const block of t.split(/\r?\n\r?\n/)) {
    const data = block.split(/\r?\n/).filter(l => l.startsWith("data:")).map(l => l.slice(5).trim()).join("\n");
    if (!data) continue;
    try { const p = JSON.parse(data); out.push(...(Array.isArray(p) ? p : [p])); } catch {}
  }
  return out;
}

function safePath(rel) {
  const normalized = rel.replace(/\\/g, "/").replace(/^\/+/, "");
  if (normalized.split("/").some(part => part === "..")) throw new Error(`unsafe path: ${rel}`);
  return normalized;
}

async function main() {
  const c = new Client();
  await c.init();
  console.log("MCP v2 ready");

  const canvas = await c.call("canvas_list", { projectId, pageSize: 100 });
  const canvasNodes = canvas.canvasNodes ?? canvas.nodes ?? [];

  // Walk directories breadth-first.
  const dirs = [""];
  const files = new Map();
  const seenDirs = new Set();
  while (dirs.length) {
    const dir = dirs.shift();
    if (seenDirs.has(dir)) continue;
    seenDirs.add(dir);
    let token;
    do {
      const args = { projectId, pageSize: 1000 };
      if (dir) args.directoryPath = dir;
      if (token) args.pageToken = token;
      const res = await c.call("file_list", args);
      const entries = res.fileEntries ?? res.entries ?? res.files ?? [];
      for (const e of entries) {
        if (e.isDirectory || e.mimeType === "inode/directory") {
          const d = e.path.replace(/\/$/, "");
          if (!seenDirs.has(d)) dirs.push(d);
        } else {
          files.set(e.path, e);
        }
      }
      token = res.nextPageToken ?? res.next_page_token;
    } while (token);
  }
  console.log(`Found ${files.size} files in ${seenDirs.size} directories`);

  const all = [...files.values()];
  const manifest = { fetchedAt: new Date().toISOString(), projectId, directories: [...seenDirs], fileCount: all.length, files: all, canvasNodes };
  await mkdir(outRoot, { recursive: true });
  await writeFile(join(outRoot, "manifest.json"), JSON.stringify(manifest, null, 2));
  await writeFile(join(outRoot, "canvas.json"), JSON.stringify(canvas, null, 2));
  await writeFile(join(outRoot, "file-list.json"), JSON.stringify(all, null, 2));

  let written = 0, bytes = 0;
  for (let i = 0; i < all.length; i += 40) {
    const batch = all.slice(i, i + 40);
    const res = await c.call("file_get", { projectId, paths: batch.map(f => f.path) });
    const entries = res.files ?? res.fileEntries ?? res.entries ?? [];
    for (const f of entries) {
      const rel = safePath(f.path);
      const target = join(outRoot, "files", rel);
      await mkdir(dirname(target), { recursive: true });
      if (typeof f.content === "string") {
        await writeFile(target, f.content, "utf8");
        bytes += Buffer.byteLength(f.content);
      } else if (typeof f.data === "string") {
        const buf = Buffer.from(f.data, "base64");
        await writeFile(target, buf);
        bytes += buf.length;
      } else {
        await writeFile(target + ".meta.json", JSON.stringify(f, null, 2));
      }
      written++;
    }
  }
  console.log(`Wrote ${written} files (${(bytes / 1024 / 1024).toFixed(2)} MB) to ${outRoot}`);
}

main().catch(e => { console.error(e); process.exit(1); });
