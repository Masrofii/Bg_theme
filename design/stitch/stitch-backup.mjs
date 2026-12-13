#!/usr/bin/env node
// Pulls the Teshii Studio Stitch project (metadata + screen HTML) to disk.
// Uses the Streamable HTTP MCP endpoint with the STITCH_API_KEY env var.
import { mkdir, writeFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ENDPOINT = "https://stitch.googleapis.com/mcp";
const API_KEY = process.env.STITCH_API_KEY;
if (!API_KEY) {
  console.error("STITCH_API_KEY is not set in this process environment.");
  process.exit(1);
}

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(here, "..", "..");
const outRoot = join(here, "backup");

class StitchMcp {
  constructor() {
    this.sessionId = null;
    this.nextId = 1;
  }

  headers() {
    const h = {
      "Content-Type": "application/json",
      Accept: "application/json, text/event-stream",
      "X-Goog-Api-Key": API_KEY,
    };
    if (this.sessionId) h["Mcp-Session-Id"] = this.sessionId;
    return h;
  }

  async post(payload) {
    const res = await fetch(ENDPOINT, {
      method: "POST",
      headers: this.headers(),
      body: JSON.stringify(payload),
    });
    const sid = res.headers.get("mcp-session-id");
    if (sid) this.sessionId = sid;
    const text = await res.text();
    if (!res.ok) {
      throw new Error(`MCP HTTP ${res.status}: ${text.slice(0, 500)}`);
    }
    const messages = parseMessages(text);
    if (payload.id === undefined) return null; // notification
    const msg = messages.find((m) => m.id === payload.id) ?? messages.at(-1);
    if (!msg) throw new Error(`No JSON-RPC response. Body: ${text.slice(0, 500)}`);
    if (msg.error) throw new Error(`MCP error: ${JSON.stringify(msg.error).slice(0, 800)}`);
    return msg.result;
  }

  async initialize() {
    const result = await this.post({
      jsonrpc: "2.0",
      id: this.nextId++,
      method: "initialize",
      params: {
        protocolVersion: "2025-03-26",
        capabilities: {},
        clientInfo: { name: "teshii-stitch-backup", version: "1.0.0" },
      },
    });
    await this.post({ jsonrpc: "2.0", method: "notifications/initialized" });
    return result;
  }

  async callTool(name, args = {}) {
    const result = await this.post({
      jsonrpc: "2.0",
      id: this.nextId++,
      method: "tools/call",
      params: { name, arguments: args },
    });
    if (result?.isError) {
      const text = (result.content ?? []).map((c) => c.text ?? "").join("\n");
      throw new Error(`${name} failed: ${text.slice(0, 800)}`);
    }
    const content = result?.content ?? [];
    const textPart = content.find((c) => c.type === "text");
    if (!textPart) return result;
    try {
      return JSON.parse(textPart.text);
    } catch {
      return textPart.text;
    }
  }
}

function parseMessages(body) {
  const trimmed = body.trim();
  if (trimmed.startsWith("{") || trimmed.startsWith("[")) {
    const parsed = JSON.parse(trimmed);
    return Array.isArray(parsed) ? parsed : [parsed];
  }
  const messages = [];
  for (const block of trimmed.split(/\r?\n\r?\n/)) {
    const data = block
      .split(/\r?\n/)
      .filter((l) => l.startsWith("data:"))
      .map((l) => l.slice(5).trim())
      .join("\n");
    if (!data) continue;
    try {
      const parsed = JSON.parse(data);
      messages.push(...(Array.isArray(parsed) ? parsed : [parsed]));
    } catch {
      // ignore keep-alive / non-JSON events
    }
  }
  return messages;
}

function slugify(value) {
  return value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 80) || "screen";
}

async function main() {
  const projectId = process.argv[2] ?? "4841267129774520419";
  const mcp = new StitchMcp();
  const init = await mcp.initialize();
  console.log(`MCP ready: ${init?.serverInfo?.name ?? "unknown"} ${init?.serverInfo?.version ?? ""}`.trim());

  const project = await mcp.callTool("get_project", { name: `projects/${projectId}` });
  const screensRes = await mcp.callTool("list_screens", { projectId });
  const designSystems = await mcp.callTool("list_design_systems", { projectId });
  const screens = screensRes.screens ?? [];

  await mkdir(join(outRoot, "screens"), { recursive: true });
  await writeFile(join(outRoot, "project.json"), JSON.stringify(project, null, 2));
  await writeFile(join(outRoot, "screens.json"), JSON.stringify(screensRes, null, 2));
  await writeFile(join(outRoot, "design-systems.json"), JSON.stringify(designSystems, null, 2));

  const manifest = {
    fetchedAt: new Date().toISOString(),
    projectId,
    projectTitle: project.title,
    screenCount: screens.length,
    screens: [],
  };

  for (const [index, screen] of screens.entries()) {
    const label = `${String(index + 1).padStart(2, "0")}-${slugify(screen.title ?? screen.name)}`;
    try {
      const detail = await mcp.callTool("get_screen", { name: screen.name });
      const fileName = detail?.htmlCode?.name;
      if (!fileName) throw new Error("screen has no htmlCode file resource");
      const file = await mcp.callTool("download_file", { name: fileName });
      const html = typeof file === "string" ? file : file?.html;
      if (typeof html !== "string" || html.length === 0) {
        throw new Error("download_file returned no html");
      }
      const rel = `screens/${label}.html`;
      await writeFile(join(outRoot, rel), html);
      await writeFile(join(outRoot, `screens/${label}.json`), JSON.stringify(detail, null, 2));
      manifest.screens.push({ ...screen, label, htmlFile: rel, htmlBytes: Buffer.byteLength(html) });
      console.log(`${label}: ${(Buffer.byteLength(html) / 1024).toFixed(0)} KB`);
    } catch (error) {
      manifest.screens.push({ ...screen, label, error: String(error) });
      console.log(`${label}: FAILED - ${error}`);
    }
  }

  await writeFile(join(outRoot, "manifest.json"), JSON.stringify(manifest, null, 2));
  console.log(`Wrote backups to ${outRoot}`);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
