// Renders the downloaded Stitch reference screens to PNG at 1440x1024.
// Usage: node render-references.mjs [outDir]
import { createRequire } from "node:module";
import { readdir, mkdir, stat } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const requireFrom = createRequire(process.env.PLAYWRIGHT_BASE ?? "C:/Users/Administrator/Downloads/");
const { chromium } = requireFrom("playwright");

const here = dirname(fileURLToPath(import.meta.url));
const screensDir = join(here, "backup", "screens");
const outDir = resolve(process.argv[2] ?? join(here, "reference-renders"));
await mkdir(outDir, { recursive: true });

const files = (await readdir(screensDir)).filter(f => f.endsWith(".html")).sort();
const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 1024 }, deviceScaleFactor: 1 });

for (const file of files) {
  const name = file.replace(/\.html$/, ".png");
  const url = pathToFileURL(join(screensDir, file)).href;
  try {
    await page.goto(url, { waitUntil: "load", timeout: 120000 });
    // Let the Tailwind CDN compile and webfonts settle.
    await page.waitForFunction(() => !!globalThis.tailwind, { timeout: 60000 }).catch(() => {});
    await page.evaluate(() => document.fonts?.ready).catch(() => {});
    await page.waitForTimeout(1200);
    // Ensure the document is exactly the desktop canvas size.
    await page.evaluate(() => {
      document.documentElement.style.width = "1440px";
      document.body.style.width = "1440px";
      document.body.style.minHeight = "1024px";
    });
    await page.screenshot({ path: join(outDir, name), fullPage: false });
    const { size } = await stat(join(outDir, name));
    console.log(`${name}  ${(size / 1024).toFixed(0)} KB`);
  } catch (error) {
    console.log(`${name} FAILED: ${String(error).slice(0, 300)}`);
  }
}
await browser.close();
console.log(`Renders written to ${outDir}`);
