import { cpSync, existsSync, mkdirSync, rmSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const studio = resolve(here, "..");
const target = join(studio, "src-tauri", "resources");

if (existsSync(target)) rmSync(target, { recursive: true, force: true });
mkdirSync(target, { recursive: true });

const copies = [
  [join(studio, "backend"), join(target, "backend")],
  [join(studio, "resources", "samples"), join(target, "samples")],
];

for (const [from, to] of copies) {
  if (!existsSync(from)) {
    console.error(`missing bundle source: ${from}`);
    process.exit(1);
  }
  cpSync(from, to, { recursive: true });
}

console.log(`bundled backend + samples into ${target}`);
