#!/usr/bin/env node
// Prints v2 tool schemas so the backup script uses the exact argument names.
const API_KEY = process.env.STITCH_API_KEY;
const ENDPOINT = "https://stitch.googleapis.com/mcp/v2";
if (!API_KEY) { console.error("STITCH_API_KEY missing"); process.exit(1); }

let sessionId = null, nextId = 1;
function headers() {
  const h = { "Content-Type": "application/json", Accept: "application/json, text/event-stream", "X-Goog-Api-Key": API_KEY };
  if (sessionId) h["Mcp-Session-Id"] = sessionId;
  return h;
}
function parse(body) {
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
async function post(payload) {
  const res = await fetch(ENDPOINT, { method: "POST", headers: headers(), body: JSON.stringify(payload) });
  const sid = res.headers.get("mcp-session-id"); if (sid) sessionId = sid;
  const text = await res.text();
  if (!res.ok) throw new Error(`HTTP ${res.status}: ${text.slice(0, 300)}`);
  const msgs = parse(text);
  if (payload.id === undefined) return null;
  const msg = msgs.find(m => m.id === payload.id) ?? msgs.at(-1);
  if (!msg) throw new Error("no response");
  if (msg.error) throw new Error(JSON.stringify(msg.error));
  return msg.result;
}
const init = await post({ jsonrpc: "2.0", id: nextId++, method: "initialize", params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "schema", version: "1" } } });
await post({ jsonrpc: "2.0", method: "notifications/initialized" });
const { tools } = await post({ jsonrpc: "2.0", id: nextId++, method: "tools/list" });
const wanted = process.argv.slice(2);
for (const t of tools) {
  if (wanted.length && !wanted.includes(t.name)) continue;
  console.log(`\n### ${t.name}\n${t.description ?? ""}\n${JSON.stringify(t.inputSchema, null, 2)}`);
}
