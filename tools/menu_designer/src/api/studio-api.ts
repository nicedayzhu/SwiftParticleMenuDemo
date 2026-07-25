import { getLocale } from "../../i18n.mjs";
import type {
  GenerationResult,
  PreviewResourceResult,
  ProjectLoadResult,
  StudioProject
} from "../types/project";

interface SaveResult {
  ok: true;
  warnings: string[];
  glyphCount: number;
}

async function request<T>(path: string, init?: RequestInit): Promise<T> {
  const separator = path.includes("?") ? "&" : "?";
  const response = await fetch(`${path}${separator}locale=${getLocale()}`, {
    ...init,
    headers: {
      ...(init?.body ? { "Content-Type": "application/json" } : {}),
      ...init?.headers
    }
  });

  let payload: unknown;
  try {
    payload = await response.json();
  } catch {
    throw new Error(`HTTP ${response.status}: invalid JSON response`);
  }

  const result = payload as { ok?: boolean; error?: string };
  if (!response.ok || result.ok === false) {
    throw new Error(result.error || `HTTP ${response.status}`);
  }
  return payload as T;
}

function postProject<T>(path: string, project: StudioProject): Promise<T> {
  return request<T>(path, {
    method: "POST",
    body: JSON.stringify(project)
  });
}

export const studioApi = {
  loadProject: () => request<ProjectLoadResult>("/api/project"),
  saveProject: (project: StudioProject) =>
    postProject<SaveResult>("/api/save", project),
  refreshPreview: (project: StudioProject) =>
    postProject<PreviewResourceResult>("/api/preview", project),
  generateProject: (project: StudioProject) =>
    postProject<GenerationResult>("/api/generate", project)
};
