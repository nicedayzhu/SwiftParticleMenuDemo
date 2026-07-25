import { computed, ref } from "vue";
import { defineStore } from "pinia";
import {
  countMenuPages,
  informationPositionPresets,
  validateProject
} from "../../designer-core.mjs";
import { studioApi } from "../api/studio-api";
import { useStudioLocale } from "../composables/use-studio-locale";
import type {
  GenerationResult,
  InformationRow,
  MenuOption,
  ProjectLoadResult,
  StudioProject
} from "../types/project";
import {
  createMenuOption,
  findOptionLocation,
  flattenOptions,
  moveOption,
  removeOption
} from "../utils/menu-tree";

type BuildTone = "ready" | "busy" | "success" | "error";

interface BuildState {
  tone: BuildTone;
  title: string;
  message: string;
}

function downloadJson(project: StudioProject) {
  const content = `${JSON.stringify(project, null, 2)}\n`;
  const url = URL.createObjectURL(
    new Blob([content], { type: "application/json" })
  );
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = "menu_studio_project.json";
  anchor.click();
  URL.revokeObjectURL(url);
}

export const useDesignerStore = defineStore("designer", () => {
  const { locale, t } = useStudioLocale();
  const project = ref<StudioProject | null>(null);
  const initializing = ref(true);
  const saving = ref(false);
  const generating = ref(false);
  const generationStartedAt = ref(0);
  const generationElapsedMs = ref(0);
  const buildLog = ref(t("build.not-run"));
  const generatedLinksVisible = ref(false);
  const buildState = ref<BuildState>({
    tone: "ready",
    title: t("footer.ready"),
    message: t("footer.ready-hint")
  });

  let generationTimer: number | undefined;

  const validation = computed(() => {
    locale.value;
    return project.value ? validateProject(project.value) : null;
  });
  const menuOptions = computed(() =>
    project.value ? flattenOptions(project.value.interactive.options) : []
  );
  const menuPageCount = computed(() =>
    project.value ? countMenuPages(project.value.interactive.options) : 0
  );
  const rowCount = computed(() => project.value?.information.rows.length ?? 0);
  const segmentCount = computed(() =>
    project.value?.information.rows.reduce(
      (total, row) => total + Math.ceil(row.maxCharacters / 7),
      0
    ) ?? 0
  );
  const busy = computed(() => saving.value || generating.value);
  const hasErrors = computed(
    () => (validation.value?.errors.length ?? 0) > 0
  );

  function setBuildState(
    tone: BuildTone,
    title: string,
    message: string
  ) {
    buildState.value = { tone, title, message };
  }

  function applyLoadedProject(result: ProjectLoadResult) {
    project.value = result.project;
    if (result.warnings.length > 0) {
      setBuildState(
        "ready",
        t("project.loaded"),
        result.warnings.join(" ")
      );
    }
  }

  async function initialize() {
    initializing.value = true;
    try {
      const result = await studioApi.loadProject();
      applyLoadedProject(result);
      return result;
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      setBuildState("error", t("project.init-failed"), message);
      throw error;
    } finally {
      initializing.value = false;
    }
  }

  async function save() {
    if (!project.value) return;
    saving.value = true;
    setBuildState("busy", t("build.saving"), t("build.saving-desc"));
    try {
      const result = await studioApi.saveProject(project.value);
      setBuildState(
        "success",
        t("build.saved"),
        result.warnings.length > 0
          ? result.warnings.join(" ")
          : t("build.saved-desc")
      );
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      setBuildState("error", t("build.save-failed"), message);
      throw error;
    } finally {
      saving.value = false;
    }
  }

  function startGenerationTimer() {
    generationStartedAt.value = Date.now();
    generationElapsedMs.value = 0;
    generationTimer = window.setInterval(() => {
      generationElapsedMs.value = Date.now() - generationStartedAt.value;
    }, 100);
  }

  function stopGenerationTimer() {
    if (generationTimer !== undefined) {
      window.clearInterval(generationTimer);
      generationTimer = undefined;
    }
  }

  async function generate(): Promise<GenerationResult | null> {
    if (!project.value) return null;
    generating.value = true;
    startGenerationTimer();
    setBuildState(
      "busy",
      t("build.generating"),
      t("build.generating-desc")
    );
    buildLog.value = t("build.generator-running");
    try {
      const result = await studioApi.generateProject(project.value);
      buildLog.value = result.output || t("build.done");
      generatedLinksVisible.value = true;

      const modeMessage = result.buildPlan
        ? t(`build.plan.${result.buildPlan.mode}`)
        : result.generatedSources
          ? t("build.sources-count", {
              png: result.generatedSources.png,
              mks: result.generatedSources.mks,
              vtex: result.generatedSources.vtex,
              vpcf: result.generatedSources.vpcf
            })
          : t("build.sources-glyph", { count: result.glyphCount ?? 0 });
      const duration = Number.isFinite(result.buildElapsedMs)
        ? t("build.elapsed.seconds", {
            seconds: ((result.buildElapsedMs ?? 0) / 1000).toFixed(1)
          })
        : "";
      setBuildState("success", t("build.done"), `${modeMessage}${duration}`);
      return result;
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      buildLog.value = message;
      setBuildState(
        "error",
        t("build.failed"),
        t("build.failed-desc")
      );
      throw error;
    } finally {
      generating.value = false;
      stopGenerationTimer();
    }
  }

  async function importProject(file: File): Promise<ProjectLoadResult> {
    const imported = JSON.parse(await file.text()) as unknown;
    await studioApi.saveProject(imported as StudioProject);
    const result = await studioApi.loadProject();
    applyLoadedProject(result);
    setBuildState("success", t("project.imported"), file.name);
    return result;
  }

  function exportProject() {
    if (project.value) downloadJson(project.value);
  }

  function switchView(view: StudioProject["activeView"]) {
    if (project.value) project.value.activeView = view;
  }

  function createOption(): MenuOption {
    const usedIds = new Set(
      menuOptions.value.map((option) => option.id.toLowerCase())
    );
    let index = menuOptions.value.length + 1;
    while (usedIds.has(`action_${index}`)) index += 1;
    return createMenuOption(
      index,
      t("default.new-action", { index }),
      t("default.new-action-desc")
    );
  }

  function addRootOption() {
    const option = createOption();
    project.value?.interactive.options.push(option);
    return option;
  }

  function addChildOption(parent: MenuOption) {
    const option = createOption();
    parent.children.push(option);
    return option;
  }

  function deleteOption(option: MenuOption) {
    if (!project.value) return false;
    return removeOption(project.value.interactive.options, option);
  }

  function shiftOption(option: MenuOption, direction: -1 | 1) {
    if (!project.value) return false;
    return moveOption(project.value.interactive.options, option, direction);
  }

  function optionMoveAvailability(option: MenuOption) {
    if (!project.value) return { up: false, down: false };
    const location = findOptionLocation(
      project.value.interactive.options,
      option
    );
    return {
      up: Boolean(location && location.index > 0),
      down: Boolean(
        location && location.index < location.siblings.length - 1
      )
    };
  }

  function addInformationRow() {
    if (!project.value || project.value.information.rows.length >= 8) return;
    const usedIds = new Set(
      project.value.information.rows.map((row) => row.id.toLowerCase())
    );
    let index = project.value.information.rows.length + 1;
    while (usedIds.has(`custom_${index}`)) index += 1;
    const row: InformationRow = {
      id: `custom_${index}`,
      label: t("default.row.custom", { index }),
      source: "custom",
      dataKind: "text",
      sample: t("default.sample"),
      labelFontSize: Math.round(
        project.value.information.valueFontSize / 1.625
      ),
      labelAlignment: "Left",
      maxCharacters: 7,
      alignment: "Right",
      extraGlyphs: "",
      refreshMode: "Push",
      updateIntervalMs: 1000
    };
    project.value.information.rows.push(row);
  }

  function shiftInformationRow(index: number, direction: -1 | 1) {
    if (!project.value) return index;
    const rows = project.value.information.rows;
    const target = index + direction;
    if (target < 0 || target >= rows.length) return index;
    [rows[index], rows[target]] = [rows[target], rows[index]];
    return target;
  }

  function deleteInformationRow(index: number) {
    if (!project.value || project.value.information.rows.length <= 1) {
      return 0;
    }
    project.value.information.rows.splice(index, 1);
    return Math.min(index, project.value.information.rows.length - 1);
  }

  function applyInformationPositionPreset(presetName: string) {
    if (!project.value || presetName === "Custom") return;
    const preset = informationPositionPresets[presetName];
    if (!preset) return;
    Object.assign(project.value.information, {
      layoutX: preset.x,
      layoutY: preset.y,
      layoutScale: preset.scale
    });
  }

  function updateUnifiedFontSize(size: number) {
    if (!project.value) return;
    project.value.information.valueFontSize = size;
    const labelSize = Math.round(size / 1.625);
    project.value.information.rows.forEach((row) => {
      row.labelFontSize = labelSize;
    });
  }

  return {
    project,
    initializing,
    saving,
    generating,
    generationElapsedMs,
    buildLog,
    generatedLinksVisible,
    buildState,
    validation,
    menuOptions,
    menuPageCount,
    rowCount,
    segmentCount,
    busy,
    hasErrors,
    initialize,
    save,
    generate,
    importProject,
    exportProject,
    switchView,
    addRootOption,
    addChildOption,
    deleteOption,
    shiftOption,
    optionMoveAvailability,
    addInformationRow,
    shiftInformationRow,
    deleteInformationRow,
    applyInformationPositionPreset,
    updateUnifiedFontSize
  };
});
