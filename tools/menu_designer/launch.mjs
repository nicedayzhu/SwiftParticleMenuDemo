import { spawn, spawnSync } from "node:child_process";
import { existsSync, readdirSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const directory = path.dirname(fileURLToPath(import.meta.url));
const clientEntry = path.join(directory, "dist", "index.html");
const portIndex = process.argv.indexOf("--port");
const port = portIndex >= 0 ? Number(process.argv[portIndex + 1]) : 41737;
const noOpen = process.argv.includes("--no-open");
const url = `http://127.0.0.1:${port}`;

function newestModifiedTime(target) {
  if (!existsSync(target)) return 0;
  const stats = statSync(target);
  if (!stats.isDirectory()) return stats.mtimeMs;
  return readdirSync(target, { withFileTypes: true }).reduce(
    (latest, entry) =>
      Math.max(
        latest,
        newestModifiedTime(path.join(target, entry.name))
      ),
    stats.mtimeMs
  );
}

function clientBuildIsStale() {
  if (!existsSync(clientEntry)) return true;
  const buildTime = statSync(clientEntry).mtimeMs;
  const sourceTime = Math.max(
    newestModifiedTime(path.join(directory, "src")),
    newestModifiedTime(path.join(directory, "index.html")),
    newestModifiedTime(path.join(directory, "vite.config.ts")),
    newestModifiedTime(path.join(directory, "package.json")),
    newestModifiedTime(path.join(directory, "pnpm-lock.yaml")),
    newestModifiedTime(path.join(directory, "designer-core.mjs")),
    newestModifiedTime(path.join(directory, "i18n.mjs"))
  );
  return sourceTime > buildTime;
}

function buildClient() {
  const result = spawnSync("corepack", ["pnpm", "run", "build"], {
    cwd: directory,
    stdio: "inherit",
    windowsHide: true,
    shell: process.platform === "win32"
  });
  if (result.status !== 0) {
    throw new Error(
      `${result.error ? `${result.error.message}\n` : ""}` +
      "Menu Studio client build failed. Run `corepack pnpm install` in " +
      `${directory} and retry.`
    );
  }
}

if (clientBuildIsStale()) {
  buildClient();
}

async function isStudioRunning() {
  try {
    const response = await fetch(`${url}/api/health`, {
      signal: AbortSignal.timeout(800)
    });
    const health = await response.json();
    if (health.ok === true &&
        health.app === "swift-particle-menu-studio") {
      return { running: true, pid: health.pid ?? null };
    }
    return { running: false, pid: null };
  } catch {
    return { running: false, pid: null };
  }
}

function isProcessRunning(pid) {
  if (pid == null) return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
}

async function waitForStudioStop(pid, attempts, delayMs) {
  let offlineChecks = 0;
  for (let attempt = 0; attempt < attempts; attempt += 1) {
    await new Promise((resolve) => setTimeout(resolve, delayMs));
    const processStopped = pid == null || !isProcessRunning(pid);
    const endpointStopped = !(await isStudioRunning()).running;
    offlineChecks =
      processStopped && endpointStopped ? offlineChecks + 1 : 0;
    if (offlineChecks >= 2) return true;
  }
  return false;
}

// Shut down any previously running instance so that Node.js ESM
// module cache is cleared and the latest designer-core.mjs is used.
const current = await isStudioRunning();
let shouldStart = !current.running;
if (current.running) {
  // Try graceful shutdown first.
  let stopped = false;
  try {
    await fetch(`${url}/api/shutdown`, {
      method: "POST",
      signal: AbortSignal.timeout(2000)
    });
    stopped = await waitForStudioStop(current.pid, 24, 125);
  } catch {
    // Graceful shutdown not available on old server versions.
  }

  // Force-kill if graceful shutdown didn't work.
  if (!stopped && current.pid != null) {
    try {
      process.kill(current.pid, "SIGTERM");
      stopped = await waitForStudioStop(current.pid, 12, 150);
    } catch {
      stopped = !isProcessRunning(current.pid);
    }
  }

  if (!stopped) {
    throw new Error(
      `The previous Menu Studio process (${current.pid ?? "unknown PID"}) ` +
      "did not stop cleanly."
    );
  }
  shouldStart = true;
}

if (shouldStart) {
  const server = spawn(
    process.execPath,
    [path.join(directory, "server.mjs"), "--port", String(port)],
    {
      cwd: path.resolve(directory, "..", ".."),
      detached: true,
      stdio: "ignore",
      windowsHide: true
    }
  );
  server.unref();

  let started = false;
  for (let attempt = 0; attempt < 40; attempt += 1) {
    await new Promise((resolve) => setTimeout(resolve, 125));
    if ((await isStudioRunning()).running) {
      started = true;
      break;
    }
  }
  if (!started) {
    throw new Error(
      `Menu Studio did not start on ${url}. Check whether the port is already in use.`
    );
  }
}

console.log(`Swift Particle Menu Studio: ${url}`);
if (!noOpen) {
  const opener = spawn(
    "cmd.exe",
    ["/d", "/s", "/c", "start", "", url],
    {
      detached: true,
      stdio: "ignore",
      windowsHide: true
    }
  );
  opener.unref();
}
