import { spawn } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";

const directory = path.dirname(fileURLToPath(import.meta.url));
const portIndex = process.argv.indexOf("--port");
const port = portIndex >= 0 ? Number(process.argv[portIndex + 1]) : 41737;
const noOpen = process.argv.includes("--no-open");
const url = `http://127.0.0.1:${port}`;

async function isStudioRunning() {
  try {
    const response = await fetch(`${url}/api/health`, {
      signal: AbortSignal.timeout(800)
    });
    const health = await response.json();
    return health.ok === true &&
      health.app === "swift-particle-menu-studio";
  } catch {
    return false;
  }
}

// Shut down any previously running instance so that Node.js ESM
// module cache is cleared and the latest designer-core.mjs is used.
if (await isStudioRunning()) {
  try {
    await fetch(`${url}/api/shutdown`, {
      method: "POST",
      signal: AbortSignal.timeout(2000)
    });
    for (let attempt = 0; attempt < 20; attempt += 1) {
      await new Promise((resolve) => setTimeout(resolve, 150));
      if (!(await isStudioRunning())) {
        break;
      }
    }
  } catch {
    // Ignore shutdown errors; the process may already be gone.
  }
}

if (!(await isStudioRunning())) {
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
    if (await isStudioRunning()) {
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
