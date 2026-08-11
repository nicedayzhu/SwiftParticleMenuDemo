import { spawn } from "node:child_process";
import { createServer } from "node:http";
import {
  access,
  mkdir,
  readdir,
  readFile,
  writeFile
} from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  buildInformationBindingStub,
  countMenuPages,
  createDefaultProject,
  normalizeProject,
  toMenuDefinition,
  toParticleTextDefinition,
  validateProject
} from "./designer-core.mjs";
import { setLocale } from "./i18n.mjs";
import { SerialWorkQueue } from "./serial-work-queue.mjs";

const designerDirectory = path.dirname(fileURLToPath(import.meta.url));
const clientDirectory = path.join(designerDirectory, "dist");
const projectRoot = path.resolve(designerDirectory, "..", "..");
const authoringConfigDirectory = path.join(projectRoot, "config", "authoring");
const projectPath = path.join(authoringConfigDirectory, "menu_studio_project.json");
const menuDefinitionPath = path.join(authoringConfigDirectory, "menu_definition.json");
const particleTextPath = path.join(authoringConfigDirectory, "particle_text_ui.json");
const menuMaterialDirectory = path.join(
  projectRoot,
  "resources_src",
  "materials",
  "swift_particle_menu"
);
const menuParticleDirectory = path.join(
  projectRoot,
  "resources_src",
  "particles",
  "swift_particle_menu"
);
const buildDirectory = path.join(projectRoot, "build", "menu-studio");
const previewWorkspaceDirectory = path.join(buildDirectory, "preview");
const previewMenuDefinitionPath = path.join(previewWorkspaceDirectory, "menu_definition.json");
const previewMenuConfigPath = path.join(previewWorkspaceDirectory, "menu_config.json");
const previewParticleTextPath = path.join(previewWorkspaceDirectory, "particle_text_ui.json");
const previewActionStubPath = path.join(previewWorkspaceDirectory, "MenuActions.generated.cs.txt");
const previewMaterialDirectory = path.join(previewWorkspaceDirectory, "materials");
const previewAssetBaseUrl = "/project/build/menu-studio/preview/materials";
const previewInformationUrl = "/project/build/menu-studio/preview/particle_text_runtime.png";
const runtimeConfigStubPath = path.join(buildDirectory, "ParticleMenuHud.generated.jsonc");
const previewDirectory = path.join(projectRoot, "build", "previews");
const informationStubPath = path.join(
  projectRoot,
  "build",
  "menu-authoring",
  "ParticleTextBinding.generated.cs.txt"
);
const allowedProjectRoots = ["build", "docs", "resources_src", "tools"];
const writeBuildQueue = new SerialWorkQueue();
const portArgumentIndex = process.argv.indexOf("--port");
const port = portArgumentIndex >= 0
  ? Number(process.argv[portArgumentIndex + 1])
  : 41737;

const mimeTypes = new Map([
  [".css", "text/css; charset=utf-8"],
  [".html", "text/html; charset=utf-8"],
  [".js", "text/javascript; charset=utf-8"],
  [".json", "application/json; charset=utf-8"],
  [".mjs", "text/javascript; charset=utf-8"],
  [".png", "image/png"],
  [".svg", "image/svg+xml"],
  [".woff", "font/woff"],
  [".woff2", "font/woff2"],
  [".txt", "text/plain; charset=utf-8"]
]);

function json(response, statusCode, value) {
  const body = JSON.stringify(value);
  response.writeHead(statusCode, {
    "Cache-Control": "no-store",
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(body)
  });
  response.end(body);
}

async function readBody(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > 1024 * 1024) {
      throw new Error("Request body exceeds 1 MB.");
    }
    chunks.push(chunk);
  }
  return JSON.parse(Buffer.concat(chunks).toString("utf8"));
}

function extractLocale(request, body = null) {
  const url = new URL(request.url ?? "/", `http://127.0.0.1:${port}`);
  const queryLocale = url.searchParams.get("locale");
  if (queryLocale) return queryLocale;
  if (body && body.locale) return body.locale;
  return "zh";
}

async function fileExists(filePath) {
  try {
    await access(filePath);
    return true;
  } catch {
    return false;
  }
}

async function loadProject() {
  if (!(await fileExists(projectPath))) {
    return createDefaultProject();
  }
  return normalizeProject(JSON.parse(await readFile(projectPath, "utf8")));
}

async function generatedPreviewReady(project) {
  try {
    const expectedMenuDefinition = toMenuDefinition(project);
    const generatedMenuDefinition = JSON.parse(
      await readFile(menuDefinitionPath, "utf8")
    );
    if (JSON.stringify(generatedMenuDefinition) !==
        JSON.stringify(expectedMenuDefinition)) {
      return false;
    }

    const expectedTextDefinition = toParticleTextDefinition(project);
    const generatedTextDefinition = JSON.parse(
      await readFile(particleTextPath, "utf8")
    );
    if (JSON.stringify(generatedTextDefinition) !==
        JSON.stringify(expectedTextDefinition)) {
      return false;
    }

    const pageCount = countMenuPages(expectedMenuDefinition.options);
    const requiredAssets = [
      "menu_shell.png",
      "menu_page_total.png",
      "menu_highlight.png",
      "menu_cursor.png"
    ];
    for (let pageIndex = 0; pageIndex < pageCount; pageIndex += 1) {
      requiredAssets.push(`menu_page_status_${pageIndex + 1}.png`);
      for (let itemIndex = 0; itemIndex < 6; itemIndex += 1) {
        requiredAssets.push(
          pageIndex === 0
            ? `menu_item_${itemIndex + 1}_idle.png`
            : `menu_item_${itemIndex + 1}_page_${pageIndex + 1}_idle.png`
        );
      }
    }

    await Promise.all(
      requiredAssets.map((fileName) =>
        access(path.join(menuMaterialDirectory, fileName)))
    );
    await Promise.all([
      access(path.join(previewDirectory, "particle_text_runtime.png")),
      access(path.join(
        menuMaterialDirectory,
        `${expectedTextDefinition.ResourceName}_panel.png`
      )),
      access(path.join(
        menuMaterialDirectory,
        `${expectedTextDefinition.ResourceName}_anchor.png`
      ))
    ]);
    return true;
  } catch {
    return false;
  }
}

async function formalAssetsReady(menuDefinition, particleTextDefinition) {
  try {
    const pageCount = countMenuPages(menuDefinition.options);
    const requiredMenuAssets = [
      "menu_shell.png",
      "menu_page_total.png",
      "menu_highlight.png",
      "menu_cursor.png"
    ];
    for (let pageIndex = 0; pageIndex < pageCount; pageIndex += 1) {
      requiredMenuAssets.push(`menu_page_status_${pageIndex + 1}.png`);
      for (let itemIndex = 0; itemIndex < 6; itemIndex += 1) {
        requiredMenuAssets.push(
          pageIndex === 0
            ? `menu_item_${itemIndex + 1}_idle.png`
            : `menu_item_${itemIndex + 1}_page_${pageIndex + 1}_idle.png`
        );
      }
    }
    await Promise.all([
      ...requiredMenuAssets.map((fileName) =>
        access(path.join(menuMaterialDirectory, fileName))),
      access(path.join(menuMaterialDirectory, `${particleTextDefinition.ResourceName}_panel.png`)),
      access(path.join(menuMaterialDirectory, `${particleTextDefinition.ResourceName}_anchor.png`)),
      access(path.join(menuMaterialDirectory, `${particleTextDefinition.ResourceName}_glyph_000.png`)),
      access(path.join(menuMaterialDirectory, `${particleTextDefinition.ResourceName}_glyphs_bank_1.vtex`)),
      access(path.join(menuParticleDirectory, `${particleTextDefinition.ResourceName}_root.vpcf`)),
      access(path.join(menuParticleDirectory, "menu_hud_root.vpcf"))
    ]);
    return true;
  } catch {
    return false;
  }
}

async function selectFormalBuildMode(menuDefinition, particleTextDefinition) {
  const [currentMenuDefinition, currentParticleTextDefinition, assetsReady] =
    await Promise.all([
      readJsonOrNull(menuDefinitionPath),
      readJsonOrNull(particleTextPath),
      formalAssetsReady(menuDefinition, particleTextDefinition)
    ]);
  if (!assetsReady) {
    return { mode: "Full", reason: "missing-assets" };
  }
  const menuChanged = JSON.stringify(currentMenuDefinition) !==
    JSON.stringify(menuDefinition);
  const informationChanged = JSON.stringify(currentParticleTextDefinition) !==
    JSON.stringify(particleTextDefinition);
  if (menuChanged && informationChanged) {
    return { mode: "Full", reason: "menu-and-information" };
  }
  if (menuChanged) {
    return { mode: "MenuOnly", reason: "menu" };
  }
  if (informationChanged) {
    return { mode: "InformationOnly", reason: "information" };
  }
  return { mode: "DefinitionsOnly", reason: "unchanged" };
}

async function generatedSourceSummary() {
  const [materialFiles, particleFiles] = await Promise.all([
    readdir(menuMaterialDirectory, { withFileTypes: true }),
    readdir(menuParticleDirectory, { withFileTypes: true })
  ]);
  const materialNames = materialFiles
    .filter((entry) => entry.isFile())
    .map((entry) => entry.name);
  const particleNames = particleFiles
    .filter((entry) => entry.isFile())
    .map((entry) => entry.name);
  const countExtension = (names, extension) =>
    names.filter((name) => path.extname(name).toLowerCase() === extension).length;
  return {
    png: countExtension(materialNames, ".png"),
    mks: countExtension(materialNames, ".mks"),
    vtex: countExtension(materialNames, ".vtex"),
    vmat: countExtension(materialNames, ".vmat"),
    vpcf: countExtension(particleNames, ".vpcf"),
    compiled: false
  };
}

async function saveProject(rawProject) {
  const validation = validateProject(rawProject);
  if (validation.errors.length > 0) {
    throw new Error(validation.errors.join("\n"));
  }
  await writeFile(
    projectPath,
    `${JSON.stringify(validation.project, null, 2)}\n`,
    "utf8"
  );
  return validation;
}

async function exportDefinitions(rawProject, { persist = false } = {}) {
  const validation = validateProject(rawProject);
  if (validation.errors.length > 0) {
    throw new Error(validation.errors.join("\n"));
  }
  const menuDefinition = toMenuDefinition(validation.project);
  const particleTextDefinition = toParticleTextDefinition(validation.project);
  const output = persist
    ? {
        menuDefinitionPath,
        particleTextPath,
        actionStubPath: informationStubPath,
        runtimeConfigPath: runtimeConfigStubPath
      }
    : {
        menuDefinitionPath: previewMenuDefinitionPath,
        particleTextPath: previewParticleTextPath,
        actionStubPath: previewActionStubPath,
        runtimeConfigPath: path.join(previewWorkspaceDirectory, "ParticleMenuHud.generated.json")
      };
  await mkdir(path.dirname(output.menuDefinitionPath), { recursive: true });
  const writes = [
    writeFile(output.menuDefinitionPath, `${JSON.stringify(menuDefinition, null, 2)}\n`, "utf8"),
    writeFile(output.particleTextPath, `${JSON.stringify(particleTextDefinition, null, 2)}\n`, "utf8"),
    writeFile(output.actionStubPath, buildInformationBindingStub(validation.project), "utf8"),
    writeFile(output.runtimeConfigPath, `${JSON.stringify({ ParticleMenu: { Hud: { PositionPreset: validation.project.interactive.positionPreset } } }, null, 2)}\n`, "utf8")
  ];
  if (persist) {
    writes.push(writeFile(projectPath, `${JSON.stringify(validation.project, null, 2)}\n`, "utf8"));
  }
  await Promise.all(writes);
  return { validation, menuDefinition, particleTextDefinition };
}

async function readJsonOrNull(filePath) {
  try {
    return JSON.parse(await readFile(filePath, "utf8"));
  } catch {
    return null;
  }
}

function runBuild(mode, isolated = false) {
  const startedAt = performance.now();
  const argumentsList = [
    "-NoProfile",
    "-ExecutionPolicy",
    "Bypass",
    "-File",
    path.join(projectRoot, "tools", "build_studio_preview.ps1"),
    "-Mode",
    mode
  ];
  if (isolated) {
    argumentsList.push(
      "-MenuDefinitionPath", previewMenuDefinitionPath,
      "-MenuConfigPath", previewMenuConfigPath,
      "-ParticleTextDefinitionPath", previewParticleTextPath,
      "-OutputDir", previewMaterialDirectory,
      "-PreviewDir", previewWorkspaceDirectory,
      "-ActionStubPath", previewActionStubPath
    );
  }
  return new Promise((resolve, reject) => {
    const child = spawn(
      "pwsh",
      argumentsList,
      {
        cwd: projectRoot,
        windowsHide: true
      }
    );
    const output = [];
    const errors = [];
    child.stdout.on("data", (chunk) => output.push(chunk));
    child.stderr.on("data", (chunk) => errors.push(chunk));
    child.on("error", reject);
    child.on("close", (exitCode) => {
      const stdout = Buffer.concat(output).toString("utf8");
      const stderr = Buffer.concat(errors).toString("utf8");
      if (exitCode !== 0) {
        reject(new Error(`${stdout}\n${stderr}`.trim()));
        return;
      }
      resolve({
        stdout,
        stderr,
        elapsedMs: Math.round(performance.now() - startedAt)
      });
    });
  });
}

async function serveFile(response, filePath) {
  try {
    const content = await readFile(filePath);
    response.writeHead(200, {
      "Cache-Control": "no-store",
      "Content-Type": mimeTypes.get(path.extname(filePath).toLowerCase()) ??
        "application/octet-stream"
    });
    response.end(content);
  } catch {
    response.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
    response.end("Not found");
  }
}

function resolveDesignerFile(pathname) {
  const relative = pathname === "/"
    ? "index.html"
    : decodeURIComponent(pathname.slice(1));
  const resolved = path.resolve(clientDirectory, relative);
  return resolved.startsWith(`${clientDirectory}${path.sep}`)
    ? resolved
    : null;
}

function resolveProjectFile(pathname) {
  const relative = decodeURIComponent(pathname.slice("/project/".length));
  const firstSegment = relative.split(/[\\/]/, 1)[0];
  if (!allowedProjectRoots.includes(firstSegment)) {
    return null;
  }
  const resolved = path.resolve(projectRoot, relative);
  return resolved.startsWith(`${projectRoot}${path.sep}`) ? resolved : null;
}

await mkdir(buildDirectory, { recursive: true });

const server = createServer(async (request, response) => {
  const url = new URL(request.url ?? "/", `http://127.0.0.1:${port}`);
  try {
    if (request.method === "GET" && url.pathname === "/api/health") {
      json(response, 200, { ok: true, app: "swift-particle-menu-studio", pid: process.pid });
      return;
    }

    if (request.method === "POST" && url.pathname === "/api/shutdown") {
      json(response, 200, { ok: true });
      server.close(() => process.exit(0));
      server.closeIdleConnections?.();
      const forceExit = setTimeout(() => {
        server.closeAllConnections?.();
        process.exit(0);
      }, 500);
      forceExit.unref();
      return;
    }

    if (request.method === "GET" && url.pathname === "/api/project") {
      setLocale(extractLocale(request));
      const project = await loadProject();
      json(response, 200, {
        ok: true,
        ...validateProject(project),
        previewReady: await generatedPreviewReady(project)
      });
      return;
    }

    if (request.method === "POST" && url.pathname === "/api/save") {
      const requestProject = await readBody(request);
      setLocale(extractLocale(request, requestProject));
      const { value: result, queue } = await writeBuildQueue.enqueue(() =>
        saveProject(requestProject)
      );
      json(response, 200, {
        ok: true,
        warnings: result.warnings,
        glyphCount: result.glyphCount,
        queue
      });
      return;
    }

    if (request.method === "POST" && url.pathname === "/api/definitions") {
      const requestProject = await readBody(request);
      setLocale(extractLocale(request, requestProject));
      const { value: exported, queue } = await writeBuildQueue.enqueue(() =>
        exportDefinitions(requestProject, { persist: true })
      );
      json(response, 200, {
        ok: true,
        warnings: exported.validation.warnings,
        glyphCount: exported.validation.glyphCount,
        menuDefinition: exported.menuDefinition,
        particleTextDefinition: exported.particleTextDefinition,
        queue
      });
      return;
    }

    if (request.method === "POST" &&
        (url.pathname === "/api/generate" ||
         url.pathname === "/api/preview")) {
      const requestProject = await readBody(request);
      setLocale(extractLocale(request, requestProject));
      const isPreview = url.pathname === "/api/preview";
      const { value: generated, queue } = await writeBuildQueue.enqueue(async () => {
        const validation = validateProject(requestProject);
        if (validation.errors.length > 0) {
          throw new Error(validation.errors.join("\n"));
        }
        const buildPlan = isPreview
          ? null
          : await selectFormalBuildMode(
            toMenuDefinition(validation.project),
            toParticleTextDefinition(validation.project)
          );
        const exported = await exportDefinitions(requestProject, {
          persist: !isPreview
        });
        const build = await runBuild(
          isPreview
            ? (exported.validation.project.activeView === "information"
              ? "InformationPreview"
              : "MenuPreview")
            : buildPlan.mode,
          isPreview
        );
        return { exported, build, buildPlan };
      });
      const { exported, build, buildPlan } = generated;
      json(response, 200, {
        ok: true,
        warnings: exported.validation.warnings,
        glyphCount: exported.validation.glyphCount,
        previewReady: true,
        assetBaseUrl: isPreview
          ? previewAssetBaseUrl
          : "/project/resources_src/materials/swift_particle_menu",
        informationPreviewUrl: isPreview
          ? previewInformationUrl
          : "/project/build/previews/particle_text_runtime.png",
        buildPlan,
        buildElapsedMs: build.elapsedMs,
        generatedSources: await generatedSourceSummary(),
        output: [build.stdout, build.stderr].filter(Boolean).join("\n"),
        previewUrl: "/project/build/menu-preview/index.html",
        actionStubUrl:
          "/project/build/menu-authoring/MenuActions.generated.cs.txt",
        informationStubUrl:
          "/project/build/menu-authoring/ParticleTextBinding.generated.cs.txt",
        nextSteps: [
          "1. Copy build/menu-authoring/MenuActions.generated.cs.txt cases into src/MenuActions.cs",
          "2. Copy build/menu-authoring/ParticleTextBinding.generated.cs.txt cases into src/ParticleTextRowValues.cs",
          "3. Run: pwsh build_and_deploy.ps1",
          "4. Restart server or reload the plugin"
        ],
        queue
      });
      return;
    }

    if (request.method === "GET" && url.pathname.startsWith("/project/")) {
      const filePath = resolveProjectFile(url.pathname);
      if (!filePath) {
        response.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
        response.end("Forbidden");
        return;
      }
      await serveFile(response, filePath);
      return;
    }

    if (request.method === "GET") {
      const filePath = resolveDesignerFile(url.pathname);
      if (filePath && await fileExists(filePath)) {
        await serveFile(response, filePath);
        return;
      }
      if (
        !url.pathname.startsWith("/api/") &&
        !path.extname(url.pathname)
      ) {
        await serveFile(response, path.join(clientDirectory, "index.html"));
        return;
      }
    }

    response.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
    response.end("Not found");
  } catch (error) {
    json(response, 400, {
      ok: false,
      error: error instanceof Error ? error.message : String(error)
    });
  }
});

server.listen(port, "127.0.0.1", async () => {
  await writeFile(
    path.join(buildDirectory, "server.json"),
    `${JSON.stringify({ pid: process.pid, port }, null, 2)}\n`,
    "utf8"
  );
  console.log(`Swift Particle Menu Studio: http://127.0.0.1:${port}`);
});
