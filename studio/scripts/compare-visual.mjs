// Pixel-level comparison of Stitch reference renders against live app captures.
// Usage: node scripts/compare-visual.mjs
import { chromium } from "playwright";
import { mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { basename, join, resolve } from "node:path";

const referenceDir = resolve(process.env.REFERENCE_DIR ?? join("..", "design", "stitch", "reference-renders"));
const captureDir = resolve(process.env.CAPTURE_DIR ?? join("..", "design", "stitch", "visual"));
const diffDir = resolve(process.env.DIFF_DIR ?? join("..", "design", "stitch", "diffs"));
mkdirSync(diffDir, { recursive: true });

const names = readdirSync(referenceDir)
  .filter((name) => name.endsWith(".png"))
  .sort();

if (names.length === 0) {
  console.error(`no reference renders in ${referenceDir}`);
  process.exit(1);
}

const executablePath =
  process.env.CHROME_PATH ??
  join(process.env.LOCALAPPDATA ?? "", "ms-playwright", "chromium-1255", "chrome-win64", "chrome.exe");

const browser = await chromium.launch({ executablePath });
const page = await browser.newPage();

const compareInPage = async (referenceUrl, captureUrl) => {
  return page.evaluate(
    async ({ referenceUrl, captureUrl }) => {
      const load = (url) =>
        new Promise((resolve, reject) => {
          const image = new Image();
          image.onload = () => resolve(image);
          image.onerror = reject;
          image.src = url;
        });

      const [reference, capture] = await Promise.all([load(referenceUrl), load(captureUrl)]);
      const width = Math.max(reference.naturalWidth, capture.naturalWidth);
      const height = Math.max(reference.naturalHeight, capture.naturalHeight);

      const draw = (image) => {
        const canvas = document.createElement("canvas");
        canvas.width = width;
        canvas.height = height;
        const context = canvas.getContext("2d", { willReadFrequently: true });
        context.drawImage(image, 0, 0, width, height);
        return context.getImageData(0, 0, width, height).data;
      };

      const referenceData = draw(reference);
      const captureData = draw(capture);
      const diff = document.createElement("canvas");
      diff.width = width;
      diff.height = height;
      const diffContext = diff.getContext("2d", { willReadFrequently: true });
      const diffImage = diffContext.createImageData(width, height);
      const diffPixels = diffImage.data;

      let total = 0;
      let changed = 0;
      let strong = 0;
      for (let index = 0; index < referenceData.length; index += 4) {
        const red = Math.abs(referenceData[index] - captureData[index]);
        const green = Math.abs(referenceData[index + 1] - captureData[index + 1]);
        const blue = Math.abs(referenceData[index + 2] - captureData[index + 2]);
        const delta = Math.max(red, green, blue);
        total += red + green + blue;
        if (delta > 24) changed += 1;
        if (delta > 64) strong += 1;
        const boost = Math.min(255, delta * 3);
        diffPixels[index] = boost;
        diffPixels[index + 1] = Math.round(boost * 0.35);
        diffPixels[index + 2] = Math.round(boost * 0.9);
        diffPixels[index + 3] = 255;
      }
      diffContext.putImageData(diffImage, 0, 0);

      const pixels = width * height;
      return {
        width,
        height,
        meanDelta: total / (pixels * 3),
        changedRatio: changed / pixels,
        strongRatio: strong / pixels,
        diffUrl: diff.toDataURL("image/png"),
      };
    },
    { referenceUrl, captureUrl },
  );
};

let failures = 0;
const rows = [];
for (const name of names) {
  const referencePath = join(referenceDir, name);
  const capturePath = join(captureDir, name);
  let captureBase64;
  try {
    captureBase64 = readFileSync(capturePath).toString("base64");
  } catch {
    console.log(`${basename(name, ".png")}  MISSING capture ${capturePath}`);
    failures += 1;
    continue;
  }
  const referenceBase64 = readFileSync(referencePath).toString("base64");
  const metrics = await compareInPage(
    `data:image/png;base64,${referenceBase64}`,
    `data:image/png;base64,${captureBase64}`,
  );

  const diffBytes = Buffer.from(metrics.diffUrl.split(",")[1], "base64");
  const diffPath = join(diffDir, name);
  writeFileSync(diffPath, diffBytes);

  const label = basename(name, ".png");
  rows.push({ label, ...metrics });
  console.log(
    `${label.padEnd(24)} mean ${metrics.meanDelta.toFixed(1).padStart(5)}  ` +
      `changed ${(metrics.changedRatio * 100).toFixed(1).padStart(5)}%  ` +
      `strong ${(metrics.strongRatio * 100).toFixed(1).padStart(5)}%  ` +
      `${metrics.width}x${metrics.height}  diff ${diffPath}`,
  );
}

await browser.close();
console.log(`\n${rows.length}/${names.length} screens compared; diffs in ${diffDir}`);
