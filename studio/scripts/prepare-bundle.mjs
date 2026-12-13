import { cpSync, existsSync, mkdirSync, rmSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

const here = dirname(fileURLToPath(import.meta.url));
const studio = resolve(here, "..");
const target = join(studio, "src-tauri", "resources");
const shellProject = resolve(studio, "..", "src", "Teshii.ShellHost", "Teshii.ShellHost.csproj");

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

// Ship the native ShellHost self-contained so the installed app never depends on a
// developer SDK or a separately installed .NET desktop runtime.
if (!existsSync(shellProject)) {
  console.error(`missing ShellHost project: ${shellProject}`);
  process.exit(1);
}
const publish = spawnSync(
  "dotnet",
  [
    "publish",
    shellProject,
    "-c",
    "Release",
    "-r",
    "win-x64",
    "--self-contained",
    "true",
    "-p:PublishSingleFile=false",
    "-p:DebugType=None",
    "-o",
    join(target, "shell"),
    "--nologo",
  ],
  { stdio: "inherit", cwd: studio },
);
if (publish.status !== 0) {
  console.error("Teshii ShellHost publish failed; the installer would be missing its native shell.");
  process.exit(publish.status ?? 1);
}

console.log(`bundled backend + samples + self-contained ShellHost into ${target}`);
