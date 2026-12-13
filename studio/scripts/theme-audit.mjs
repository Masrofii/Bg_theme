// Verifies that every Studio route follows the saved Studio appearance.
// The appearance is a local UI preference; this audit never writes desktop or Windows theme state.
import { chromium } from "playwright";
import { join } from "node:path";

const base = process.env.STUDIO_URL ?? "http://127.0.0.1:1420";
const executablePath =
  process.env.CHROME_PATH ??
  join(process.env.LOCALAPPDATA ?? "", "ms-playwright", "chromium-1255", "chrome-win64", "chrome.exe");

const themes = [
  { id: "obsidian", name: "Obsidian" },
  { id: "cupertino-light", name: "Cupertino Light" },
  { id: "cupertino-dark", name: "Cupertino Dark" },
  { id: "liquid-glass", name: "Liquid Glass" },
  { id: "graphite", name: "Graphite" },
];

const routes = [
  "/",
  "/discover",
  "/wallpapers",
  "/theme",
  "/taskbar",
  "/start",
  "/widgets",
  "/cursor",
  "/crosshair",
  "/marketplace",
  "/profiles",
  "/downloads",
  "/settings",
  "/setup",
];

async function action(name, payload = {}) {
  const response = await fetch(`${base}/api/action`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ action: name, payload }),
  });
  const envelope = await response.json();
  if (!envelope.ok) throw new Error(`${name}: ${envelope.error ?? "request failed"}`);
  return envelope.data;
}

const original = await action("bootstrap");
const originalAppearance = original.settings?.appearance ?? "obsidian";

const browser = await chromium.launch({ executablePath });
const page = await browser.newPage({ viewport: { width: 1440, height: 1024 } });
const errors = [];
const failures = [];
page.on("console", (message) => {
  if (message.type() === "error") errors.push(message.text().slice(0, 300));
});
page.on("pageerror", (error) => errors.push(`pageerror: ${String(error).slice(0, 300)}`));

function check(label, condition, detail = "") {
  if (!condition) failures.push(`${label}${detail ? ` — ${detail}` : ""}`);
  process.stdout.write(`${condition ? "PASS" : "FAIL"}  ${label}${condition ? "" : `  ${detail}`}\n`);
}

try {
  // Exercise the real selector in Settings, including persistence across reload.
  await action("settings_update", { appearance: "cupertino-light" });
  await page.goto(`${base}/#/settings`, { waitUntil: "domcontentloaded" });
  await page.getByRole("heading", { name: "Settings & Diagnostics", exact: true }).waitFor({ timeout: 30000 });
  await page.getByRole("button", { name: /Cupertino Dark/ }).click();
  await page.waitForFunction(
    () => document.documentElement.dataset.studioTheme === "cupertino-dark",
    { timeout: 15000 },
  );
  await page.reload({ waitUntil: "domcontentloaded" });
  await page.getByRole("heading", { name: "Settings & Diagnostics", exact: true }).waitFor({ timeout: 30000 });
  const reloadedTheme = await page.evaluate(() => document.documentElement.dataset.studioTheme);
  check("Settings selector applies and persists Cupertino Dark", reloadedTheme === "cupertino-dark", reloadedTheme);

  for (const theme of themes) {
    await action("settings_update", { appearance: theme.id });
    for (const route of routes) {
      await page.goto(`${base}/?appearance=${theme.id}#${route}`, { waitUntil: "domcontentloaded" });
      await page.waitForSelector("#studio-main", { timeout: 30000 });
      await page.waitForFunction(
        () => {
          const main = document.getElementById("studio-main");
          return !!main && main.innerText.length > 40 && !main.innerText.includes("Reading your desktop");
        },
        { timeout: 60000 },
      );
      const probe = await page.evaluate(() => {
        const root = getComputedStyle(document.documentElement);
        const channel = root.getPropertyValue("--color-surface-lowest").trim().split(/\s+/).join(", ");
        return {
          attr: document.documentElement.dataset.studioTheme,
          body: getComputedStyle(document.body).backgroundColor,
          expected: `rgb(${channel})`,
        };
      });
      check(
        `${theme.name} ${route}`,
        probe.attr === theme.id && probe.body === probe.expected,
        `attr=${probe.attr} body=${probe.body} expected=${probe.expected}`,
      );
    }
  }
} finally {
  await action("settings_update", { appearance: originalAppearance });
  await browser.close();
}

const relevantErrors = [...new Set(errors)];
check("no console errors", relevantErrors.length === 0, relevantErrors.join(" | "));
if (failures.length) {
  process.stdout.write(`\n${failures.length} theme failure(s)\n`);
  process.exitCode = 1;
} else {
  process.stdout.write("\nTheme audit passed: 5 appearances across 14 routes\n");
}
