import { chromium } from "playwright";
import { mkdirSync } from "node:fs";
import { join, resolve } from "node:path";

const base = process.env.STUDIO_URL ?? "http://127.0.0.1:1420";
const outDir = resolve(process.env.CAPTURE_DIR ?? join("..", "design", "stitch", "visual"));
mkdirSync(outDir, { recursive: true });

const routes = [
  ["01-home-live-desktop", "/"],
  ["02-discover", "/discover"],
  ["03-wallpaper-library", "/wallpapers"],
  ["04-theme-studio", "/theme"],
  ["05-taskbar-studio", "/taskbar"],
  ["06-start-menu-studio", "/start"],
  ["07-widget-studio", "/widgets"],
  ["08-cursor-studio", "/cursor"],
  ["09-crosshair-studio", "/crosshair"],
  ["10-theme-marketplace", "/marketplace"],
  ["11-profiles", "/profiles"],
  ["12-downloads", "/downloads"],
  ["13-settings", "/settings"],
  ["14-setup-wizard", "/setup"],
];

const executablePath =
  process.env.CHROME_PATH ??
  join(process.env.LOCALAPPDATA ?? "", "ms-playwright", "chromium-1255", "chrome-win64", "chrome.exe");

const browser = await chromium.launch({ executablePath });
const context = await browser.newContext({
  viewport: { width: 1440, height: 1024 },
  deviceScaleFactor: 1,
  colorScheme: "dark",
});
const page = await context.newPage();
const consoleErrors = [];
const failedResponses = [];
let currentRoute = "boot";
page.on("console", (message) => {
  if (message.type() === "error") {
    const source = message.location()?.url;
    consoleErrors.push(`[${currentRoute}] ${message.text().slice(0, 300)}${source ? ` @ ${source}` : ""}`);
  }
});
page.on("pageerror", (error) => consoleErrors.push(`[${currentRoute}] pageerror: ${String(error).slice(0, 300)}`));
page.on("response", (response) => {
  if (response.status() >= 400) failedResponses.push(`${response.status()} ${response.url()}`);
});
page.on("requestfailed", (request) => {
  failedResponses.push(`failed ${request.url()} ${request.failure()?.errorText ?? ""}`.trim());
});

for (const [name, route] of routes) {
  currentRoute = name;
  await page.goto(`${base}/#${route}`, { waitUntil: "domcontentloaded" });
  await page.waitForSelector("#studio-main", { timeout: 30000 });
  await page.waitForFunction(
    () => {
      const main = document.getElementById("studio-main");
      return !!main && main.innerText.length > 40 && !main.innerText.includes("Reading your desktop");
    },
    { timeout: 60000 },
  );
  await page.waitForTimeout(700);
  await page.screenshot({ path: join(outDir, `${name}.png`) });
  process.stdout.write(`captured ${name}\n`);
}

await browser.close();
if (failedResponses.length) {
  const relevant = [...new Set(failedResponses)].filter((line) => !line.includes("net::ERR_ABORTED"));
  if (relevant.length) process.stdout.write(`\nfailed requests (${relevant.length}):\n${relevant.join("\n")}\n`);
}
if (consoleErrors.length) {
  process.stdout.write(`\nconsole errors (${consoleErrors.length}):\n${[...new Set(consoleErrors)].join("\n")}\n`);
} else {
  process.stdout.write("\nno console errors\n");
}
