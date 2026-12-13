#!/usr/bin/env node
// Diagnostic probe for Stitch MCP v1/v2 tool and resource surfaces.
const API_KEY = process.env.STITCH_API_KEY;
if (!API_KEY) {
  console.error("STITCH_API_KEY missing");
  process.exit(1);
}
const PROJECT = process.argv[2] ?? "4841267129774520419";

class Client {
  constructor(base) {
    this.base = base;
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
    const res = await fetch(this.base, { method: "POST", headers: this.headers(), body: JSON.stringify(payload) });
    const sid = res.headers.get("mcp-session-id");
    if (sid) this.sessionId = sid;
    const text = await res.text();
    if (!res.ok) throw new Error(`HTTP ${res.status}: ${text.slice(0, 300)}`);
    const msgs = parseMessages(text);
    if (payload.id === undefined) return null;
    const msg = msgs.find((m) => m.id === payload.id) ?? msgs.at(-1);
    if (!msg) throw new Error(`no response: ${text.slice(0, 300)}`);
    if (msg.error) throw new Error(JSON.stringify(msg.error).slice(0, 500));
    return msg.result;
  }
  async init() {
    const r = await this.post({
      jsonrpc: "2.0", id: this.nextId++, method: "initialize",
      params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "teshii-probe", version: "1.0.0" } },
    });
    await this.post({ jsonrpc: "2.0", method: "notifications/initialized" });
    return r;
  }
  async rpc(method, params) {
    return this.post({ jsonrpc: "2.0", id: this.nextId++, method, params });
  }
  async call(name, args) {
    const r = await this.rpc("tools/call", { name, arguments: args });
    if (r?.isError) throw new Error((r.content ?? []).map((c) => c.text).join("\n").slice(0, 500));
    const text = (r?.content ?? []).find((c) => c.type === "text")?.text;
    try { return text ? JSON.parse(text) : r; } catch { return text ?? r; }
  }
}

function parseMessages(body) {
  const t = body.trim();
  if (t.startsWith("{") || t.startsWith("[")) {
    const p = JSON.parse(t);
    return Array.isArray(p) ? p : [p];
  }
  const out = [];
  for (const block of t.split(/\r?\n\r?\n/)) {
    const data = block.split(/\r?\n/).filter((l) => l.startsWith("data:")).map((l) => l.slice(5).trim()).join("\n");
    if (!data) continue;
    try { const p = JSON.parse(data); out.push(...(Array.isArray(p) ? p : [p])); } catch {}
  }
  return out;
}

async function probe(base) {
  const label = base.replace("https://stitch.googleapis.com", "");
  const c = new Client(base);
  try {
    const init = await c.init();
    const tools = [];
    let cursor;
    do {
      const r = await c.rpc("tools/list", cursor ? { cursor } : {});
      tools.push(...(r.tools ?? []));
      cursor = r.nextCursor;
    } while (cursor);
    console.log(`\n=== ${label} === server=${init?.serverInfo?.name ?? "?"} tools=${tools.length}`);
    console.log(tools.map((t) => t.name).join(", "));
    return { client: c, tools };
  } catch (e) {
    console.log(`\n=== ${label} === FAILED: ${String(e).slice(0, 300)}`);
    return null;
  }
}

async function main() {
  const v1 = await probe("https://stitch.googleapis.com/mcp");
  const v2 = await probe("https://stitch.googleapis.com/mcp/v2");
  const target = v2 ?? v1;
  if (!target) return;
  const names = new Set(target.tools.map((t) => t.name));
  for (const name of ["file_list", "canvas_list", "file_read"]) {
    if (!names.has(name)) continue;
    for (const args of [{ project_id: PROJECT }, { projectId: PROJECT }, { project: PROJECT }, {}]) {
      try {
        const r = await target.client.call(name, args);
        console.log(`\n${name}(${JSON.stringify(args)}) =>`, JSON.stringify(r).slice(0, 2500));
        break;
      } catch (e) {
        console.log(`${name}(${JSON.stringify(args)}) failed: ${String(e).slice(0, 200)}`);
      }
    }
  }
  const candidates = ["DESIGN.md", "design.md", "README.md", "design-system.json", "theme.json", "project.json", "assets/DESIGN.md"];
  for (const path of candidates) {
    const uri = `stitch://projects/${PROJECT}/files/${path}`;
    try {
      const r = await target.client.rpc("resources/read", { uri });
      const contents = r?.contents ?? [];
      console.log(`\nresources/read ${path} => ${contents.length} content(s)`, JSON.stringify(contents.map((c) => ({ uri: c.uri, mime: c.mimeType, len: (c.text ?? "").length, blobLen: (c.blob ?? "").length }))).slice(0, 600));
      if (contents[0]?.text) console.log(contents[0].text.slice(0, 400));
    } catch (e) {
      console.log(`resources/read ${path} failed: ${String(e).slice(0, 160)}`);
    }
  }
}

main().catch((e) => { console.error(e); process.exit(1); });
