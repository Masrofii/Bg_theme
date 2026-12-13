// Exercises the real ShellHost controls exposed on the Taskbar page:
// module switches, Launchpad toggle and host restart. Every assertion is read
// back from the backend, not inferred from the button state alone.
import { chromium } from "playwright";
import { join } from "node:path";

const base = process.env.STUDIO_URL ?? "http://127.0.0.1:1420";
const executablePath =
  process.env.CHROME_PATH ??
  join(process.env.LOCALAPPDATA ?? "", "ms-playwright", "chromium-1255", "chrome-win64", "chrome.exe");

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

const shell = await action("shell_status");
if (!shell.available) throw new Error("ShellHost is not available; build or install it first.");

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

async function waitForShell(predicate, label, timeout = 20000) {
  const deadline = Date.now() + timeout;
  let last = null;
  while (Date.now() < deadline) {
    last = await action("shell_status");
    if (predicate(last)) return last;
    await new Promise((resolve) => setTimeout(resolve, 350));
  }
  throw new Error(`${label} timed out; last state: ${JSON.stringify(last?.modules)}`);
}

try {
  await page.goto(`${base}/#/taskbar`, { waitUntil: "domcontentloaded" });
  await page.getByRole("heading", { name: "Taskbar Studio", exact: true }).waitFor({ timeout: 30000 });
  await page.getByText("Desktop shell", { exact: true }).waitFor({ timeout: 15000 });

  const menuSwitch = page.getByRole("switch", { name: "Menu bar" });
  check("Desktop shell exposes Menu bar switch", (await menuSwitch.count()) === 1);
  const before = await menuSwitch.getAttribute("aria-checked");
  await menuSwitch.click();
  const hidden = await waitForShell((state) => !state.modules?.topBar?.enabled, "menu bar disable");
  check("Menu bar switch reaches ShellHost", hidden.modules?.topBar?.enabled === false, `before=${before}`);
  await menuSwitch.click();
  const shown = await waitForShell((state) => state.modules?.topBar?.enabled, "menu bar enable");
  check("Menu bar switch restores the live window", shown.modules?.topBar?.enabled === true);

  await page.getByRole("button", { name: "Open Launchpad", exact: true }).click();
  const open = await waitForShell((state) => state.modules?.launchpad?.visible, "launchpad open");
  check("Launchpad button opens the real window", open.modules?.launchpad?.visible === true);
  await action("shell_launchpad", {});
  await waitForShell((state) => !state.modules?.launchpad?.visible, "launchpad close");
  check("Launchpad closes again", true);

  const oldPid = (await action("shell_status")).pid;
  await page.getByRole("button", { name: "Restart host", exact: true }).click();
  const restarted = await waitForShell(
    (state) => state.running && state.pid && state.pid !== oldPid,
    "host restart",
    30000,
  );
  check("Restart host returns a new live pid", restarted.running && restarted.pid !== oldPid, `old=${oldPid} new=${restarted.pid}`);

  await page.screenshot({ path: join(process.env.CAPTURE_DIR ?? ".", "taskbar-shell-controls.png"), fullPage: false });
} finally {
  await action("shell_set_widgets", { topBar: true, nowPlaying: true, spectrum: true, dock: true, launchpad: true }).catch(() => {});
  if (await action("shell_status").then((state) => state.modules?.launchpad?.visible).catch(() => false)) {
    await action("shell_launchpad", {}).catch(() => {});
  }
  await browser.close();
}

const relevantErrors = [...new Set(errors)];
check("no console errors", relevantErrors.length === 0, relevantErrors.join(" | "));
if (failures.length) {
  process.stdout.write(`\n${failures.length} shell control failure(s)\n`);
  process.exitCode = 1;
} else {
  process.stdout.write("\nShell control audit passed\n");
}
