import { chromium } from "playwright";
import { join } from "node:path";

const base = process.env.STUDIO_URL ?? "http://127.0.0.1:1420";
const executablePath = join(process.env.LOCALAPPDATA ?? "", "ms-playwright", "chromium-1255", "chrome-win64", "chrome.exe");
const browser = await chromium.launch({ executablePath });
const page = await browser.newPage({ viewport: { width: 1440, height: 1024 } });
const failures = [];
page.on("response", (response) => {
  if (response.status() >= 400) failures.push(`${response.status()} ${response.url()}`);
});
const routes = ["/", "/discover", "/wallpapers", "/theme", "/taskbar", "/start", "/widgets", "/cursor", "/crosshair", "/marketplace", "/profiles", "/downloads", "/settings", "/setup"];
for (const route of routes) {
  await page.goto(`${base}/#${route}`, { waitUntil: "networkidle" }).catch(() => {});
  await page.waitForTimeout(600);
}
await browser.close();
process.stdout.write(failures.length ? [...new Set(failures)].join("\n") : "none");
