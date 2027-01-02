// Invoked only by test-headless.py inside its ephemeral Wayland session.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { setTimeout as sleep } from "node:timers/promises";

const runtime = process.env.XDG_RUNTIME_DIR ?? "";
assert.match(runtime, /^\/run\/user\/\d+\/agent-desktop\/check-[0-9a-f]{10}$/);
assert.equal(process.cwd(), runtime + "/home");
assert.equal(process.env.XDG_SESSION_TYPE, "wayland");
assert.equal(process.env.SSH_AUTH_SOCK, undefined);
assert.equal(process.env.DISPLAY, undefined);
assert.equal(readFileSync("/proc/net/route", "utf8").trim().split("\n").length, 1);

const [modulePath, executablePath] = process.argv.slice(2);
const { chromium } = createRequire(import.meta.url)(modulePath);
const browser = await chromium.launch({
  executablePath,
  headless: false,
  chromiumSandbox: true,
  timeout: 9000,
  args: ["--ozone-platform=wayland", "--disable-gpu", "--disable-background-networking",
    "--disable-sync", "--no-first-run", "--password-store=basic"],
});
try {
  const context = await browser.newContext({ offline: true, serviceWorkers: "block" });
  const page = await context.newPage();
  const title = "Virtual session fixture";
  await page.setContent(`<title>${title}</title><button onclick="this.textContent=42">Click</button>`);
  const button = page.getByRole("button");
  await button.click({ timeout: 3000 });
  assert.equal(await button.textContent(), "42");
  // DOM readiness can precede the compositor's next frame.
  let mapped = false;
  for (let attempt = 0; attempt < 60 && !mapped; attempt++) {
    const windows: { title?: string }[] = JSON.parse(
      execFileSync("niri", ["msg", "--json", "windows"], { encoding: "utf8", timeout: 2000 })
    );
    mapped = windows.some(window => window.title?.includes(title));
    if (!mapped) await sleep(100);
  }
  assert.ok(mapped, "expected the synthetic browser window in the test compositor");
  console.log("PASS: offline headed Playwright, sandboxed Wayland Chromium", browser.version());
} finally {
  await browser.close();
}
