import { computed, ref, watch, type WatchStopHandle } from "vue";
import { defineStore } from "pinia";
import { studioApi } from "../api/studio-api";
import type {
  GenerationResult,
  PreviewResourceResult
} from "../types/project";
import { useDesignerStore } from "./designer";

const FORMAL_MENU_ASSET_URL =
  "/project/resources_src/materials/swift_particle_menu";
const FORMAL_INFORMATION_URL =
  "/project/build/previews/particle_text_runtime.png";

export const usePreviewStore = defineStore("preview", () => {
  const designer = useDesignerStore();
  const ready = ref(false);
  const dirty = ref(false);
  const syncing = ref(false);
  const error = ref("");
  const assetBaseUrl = ref(FORMAL_MENU_ASSET_URL);
  const informationPreviewUrl = ref(FORMAL_INFORMATION_URL);
  const assetVersion = ref(Date.now());
  const revision = ref(0);
  const refreshRequested = ref(false);
  let stopAutoSyncHandle: WatchStopHandle | undefined;
  let stopBusyWatchHandle: WatchStopHandle | undefined;
  let refreshTimer: number | undefined;

  const status = computed<"idle" | "dirty" | "syncing" | "ready" | "error">(
    () => {
      if (error.value) return "error";
      if (syncing.value) return "syncing";
      if (dirty.value) return "dirty";
      if (ready.value) return "ready";
      return "idle";
    }
  );

  function clearScheduledRefresh() {
    if (refreshTimer !== undefined) {
      window.clearTimeout(refreshTimer);
      refreshTimer = undefined;
    }
  }

  function scheduleRefresh(delay = 700) {
    clearScheduledRefresh();
    refreshTimer = window.setTimeout(() => {
      refreshTimer = undefined;
      void refresh();
    }, delay);
  }

  function initialize(previewReady: boolean) {
    ready.value = previewReady;
    dirty.value = !previewReady;
    error.value = "";
    assetVersion.value = Date.now();
  }

  function markDirty() {
    dirty.value = true;
    revision.value += 1;
    scheduleRefresh();
  }

  function startAutoSync() {
    stopAutoSyncHandle?.();
    stopBusyWatchHandle?.();
    stopAutoSyncHandle = watch(
      () => designer.project,
      () => markDirty(),
      { deep: true }
    );
    stopBusyWatchHandle = watch(
      () => designer.busy,
      (isBusy) => {
        if (!isBusy && refreshRequested.value) {
          refreshRequested.value = false;
          scheduleRefresh(0);
        }
      }
    );
  }

  function stopAutoSync() {
    stopAutoSyncHandle?.();
    stopBusyWatchHandle?.();
    stopAutoSyncHandle = undefined;
    stopBusyWatchHandle = undefined;
    clearScheduledRefresh();
  }

  function applyResources(result: PreviewResourceResult | GenerationResult) {
    assetBaseUrl.value = result.assetBaseUrl;
    informationPreviewUrl.value = result.informationPreviewUrl;
    assetVersion.value = Date.now();
    ready.value = true;
    error.value = "";
  }

  function adoptResources(result: GenerationResult) {
    clearScheduledRefresh();
    refreshRequested.value = false;
    applyResources(result);
    dirty.value = false;
  }

  async function refresh() {
    if (!designer.project) return;
    if (designer.busy || syncing.value) {
      refreshRequested.value = true;
      return;
    }

    const activeRevision = revision.value;
    syncing.value = true;
    error.value = "";
    try {
      const result = await studioApi.refreshPreview(designer.project);
      applyResources(result);
      dirty.value = activeRevision !== revision.value;
    } catch (cause) {
      error.value =
        cause instanceof Error ? cause.message : String(cause);
    } finally {
      syncing.value = false;
    }

    if (
      refreshRequested.value ||
      activeRevision !== revision.value
    ) {
      refreshRequested.value = false;
      scheduleRefresh(0);
    }
  }

  function resourceUrl(fileName: string) {
    return `${assetBaseUrl.value}/${fileName}?v=${assetVersion.value}`;
  }

  function informationUrl() {
    return `${informationPreviewUrl.value}?v=${assetVersion.value}`;
  }

  return {
    ready,
    dirty,
    syncing,
    error,
    assetBaseUrl,
    informationPreviewUrl,
    assetVersion,
    status,
    initialize,
    startAutoSync,
    stopAutoSync,
    refresh,
    adoptResources,
    resourceUrl,
    informationUrl
  };
});
