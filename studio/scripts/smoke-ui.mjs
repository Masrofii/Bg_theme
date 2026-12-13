import { chromium } from "playwright";
import { join } from "node:path";

const base = process.env.STUDIO_URL ?? "http://127.0.0.1:1420";
const executablePath = join(process.env.LOCALAPPDATA ?? "", "ms-playwright", "chromium-1255", "chrome-win64", "chrome.exe");

const browser = await chromium.launch({ executablePath });
const page = await browser.newPage({ viewport: { width: 1440, height: 1024 } });
const errors = [];
const failures = [];
page.on("console", (message) => {
  if (message.type() === "error") errors.push(message.text().slice(0, 300));
});
page.on("pageerror", (error) => errors.push(`pageerror: ${String(error).slice(0, 300)}`));

function step(name, ok, extra = "") {
  if (!ok) failures.push(`${name}${extra ? ` — ${extra}` : ""}`);
  process.stdout.write(`${ok ? "PASS" : "FAIL"}  ${name}${ok ? "" : `  ${extra}`}\n`);
}

await page.goto(base, { waitUntil: "domcontentloaded" });
await page.getByRole("heading", { name: "Live Desktop", exact: true }).waitFor({ timeout: 45000 });
step("boot reaches Live Desktop", true);

const sampleBadges = await page.getByText("Sample", { exact: true }).count();
step("Home marks bundled scenes", sampleBadges > 0, `found ${sampleBadges}`);

await page.getByRole("button", { name: "Refresh local state" }).click();
await page.waitForTimeout(4500);
step(
  "Home refresh round-trips bootstrap",
  (await page.getByRole("heading", { name: "Live Desktop", exact: true }).count()) === 1,
);

const routes = [
  ["Discover", "/discover", "Discover Wallpapers"],
  ["Wallpaper Library", "/wallpapers", "Wallpaper Library"],
  ["Theme Studio", "/theme", "Theme Studio"],
  ["Taskbar Studio", "/taskbar", "Taskbar Studio"],
  ["Start Menu Studio", "/start", "Start Menu Studio"],
  ["Widget Studio", "/widgets", "Widget Studio"],
  ["Cursor Studio", "/cursor", "Cursor Studio"],
  ["Crosshair Studio", "/crosshair", "Crosshair Studio"],
  ["Marketplace", "/marketplace", "Marketplace"],
  ["Profiles", "/profiles", "Profiles"],
  ["Downloads", "/downloads", "Downloads & Builds"],
  ["Settings", "/settings", "Settings & Diagnostics"],
];

for (const [label, path, heading] of routes) {
  await page.getByRole("link", { name: label, exact: true }).click();
  const shown = await page
    .getByRole("heading", { name: heading, exact: true })
    .waitFor({ timeout: 15000 })
    .then(() => true)
    .catch(() => false);
  const hash = await page.evaluate(() => window.location.hash);
  step(`route ${path}`, shown && hash === `#${path}`, `hash=${hash}`);
}

await page.goto(`${base}/#/setup`, { waitUntil: "domcontentloaded" });
const setupShown = await page
  .getByRole("heading", { name: "Setup & Readiness", exact: true })
  .waitFor({ timeout: 15000 })
  .then(() => true)
  .catch(() => false);
step("route /setup", setupShown);

await page.keyboard.press("Control+K");
const palette = page.getByRole("dialog").or(page.getByPlaceholder(/command|search/i)).first();
const paletteOpen = await palette.waitFor({ timeout: 5000 }).then(() => true).catch(() => false);
step("command palette opens with Ctrl+K", paletteOpen);
if (paletteOpen) {
  await page.keyboard.press("Escape");
  await page.waitForTimeout(400);
}

await page.goto(`${base}/#/settings`, { waitUntil: "domcontentloaded" });
await page.getByRole("heading", { name: "Settings & Diagnostics", exact: true }).waitFor({ timeout: 20000 });
await page.getByRole("button", { name: /Reinstall sample scenes/i }).click();
const toast = await page
  .getByText("Bundled sample scenes installed", { exact: false })
  .waitFor({ timeout: 90000 })
  .then(() => true)
  .catch(() => false);
step("Settings reinstalls sample scenes (real action)", toast);

await page.waitForTimeout(1200);
step("no console errors", errors.length === 0, errors.join(" | "));
await browser.close();

if (failures.length) {
  process.stdout.write(`\n${failures.length} failure(s)\n`);
  process.exitCode = 1;
} else {
  process.stdout.write("\nUI smoke passed\n");
}
